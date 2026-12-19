/* ---- environment stand-ins (mock data and a directory-check stub) ---- */
%macro rsk_mkdirs_and_verify(dir);
    %put NOTE: using directory &dir;
%mend;
%let slam_lasr_library_name=mock;
libname mockdata "%sysfunc(pathname(work))";

data mockdata.custom_sl_journal_flat;
    length INSURANCE_CONTRACT_GROUP_ID $30 ENTRY_TYPE_CD $10;
    input ACCOUNTING_EVENT_TK ASOFDATE :date9. GL_ACCOUNT_ID INSURANCE_CONTRACT_GROUP_ID $ ENTRY_TYPE_CD $;
    format ASOFDATE date9.;
    datalines;
1001 31DEC2020 4100 ICG_LIFE_A NORMAL
1002 31DEC2020 4100 ICG_LIFE_A NORMAL
1003 31DEC2020 4200 ICG_LIFE_A ERECLASS
1004 31DEC2020 4100 ICG_HEALTH_B NORMAL
1005 31DEC2020 4300 ICG_LIFE_C ERECLASS
;
run;


/* orig_ table as store_table would have written it before the delete adjustment */
libname test "%sysfunc(pathname(work))";
proc sql;
    create table test.orig_life as
    select min(ACCOUNTING_EVENT_TK) as ACCOUNTING_EVENT_TK, ASOFDATE, GL_ACCOUNT_ID, INSURANCE_CONTRACT_GROUP_ID
    from mockdata.custom_sl_journal_flat
    where INSURANCE_CONTRACT_GROUP_ID contains "ICG_LIFE";
quit;

/* ---- the macro from delete_check.sas ---- */
options mprint mlogic symbolgen;

%macro ifrs17_delete_check(slam_lasr_library_name=mock,
    outdir=$main::basepath/log/out_17, table_name=custom_sl_journal_flat, testdir=$main::basepath/test_files,
    ICG_code = , ICG_code_short = ,  EOP_check = N, delete = N);
    %rsk_mkdirs_and_verify(&outdir.);
    %rsk_mkdirs_and_verify(&testdir.);

    libname SLAMLSR "%sysfunc(pathname(work))";
    libname out "&outdir";
    libname test "&testdir";

    %if &EOP_check = N
        %then %do;
    /*Keeping rows from current table where the TK is in original table*/
    /*The table generated should be the same as original if no rows were deleted*/
    proc sql;
        create table test.updated_&ICG_code_short as
		select min(ACCOUNTING_EVENT_TK) as ACCOUNTING_EVENT_TK, ASOFDATE, GL_ACCOUNT_ID, INSURANCE_CONTRACT_GROUP_ID from SLAMLSR.&table_name
        where INSURANCE_CONTRACT_GROUP_ID contains &ICG_code;
        quit;
    %end;
    %else %do;
    proc sql;
        create table test.updated_&ICG_code_short as
		select min(ACCOUNTING_EVENT_TK) as ACCOUNTING_EVENT_TK, ASOFDATE, GL_ACCOUNT_ID, INSURANCE_CONTRACT_GROUP_ID from SLAMLSR.&table_name
        where INSURANCE_CONTRACT_GROUP_ID contains &ICG_code and ENTRY_TYPE_CD = "ERECLASS";
        quit;
    %end;

    /*Extracting number of observations in the original_table for ICG Code*/
	proc sql noprint;
        create table result_&ICG_code_short
        as select * from test.orig_&ICG_code_short;
        %let orig_obs=&sqlobs;
    quit;

    /*Extracting number of observations in the new table to compare to original for ICG Code*/
    proc sql noprint;
        create table result_&ICG_code_short
        as select * from test.updated_&ICG_code_short;
        %let updated_obs=&sqlobs;
    quit;

    %if &delete = 'N'
       %then %do; /*when this is uncommented the cycle hangs*/
        %if &orig_obs = &updated_obs
        %then %do;
            %put --------------------------------------------------------;
            %put TEST_PASSES: NO ENTRIES WERE DELETED;
            %put --------------------------------------------------------;
            %end;
        %else %do;
           proc export data=updated_&ICG_code_short dbms=csv
                           outfile="&outdir/updated_&ICG_code_short..csv"
                           replace;
                       run;
           proc export data=test.orig_&ICG_code_short dbms=csv
                           outfile="&outdir/orig_&ICG_code_short..csv"
                           replace;
                       run;
           %put ERROR: Entries were deleted for &ICG_code;
           %put ------------------------------;
           %put Unexpected results indicating that entries were deleted;
           %put Check updated_&ICG_code_short and orig_&ICG_code_short in out_17 to see what &ICG_code entries were deleted;
           %put ------------------------------;
           %end;
      %end;
    %else %do;
        %if &orig_obs = &updated_obs
        %then %do;
                   proc export data=updated_table_&ICG_code_short dbms=csv
                                   outfile="&outdir/updated_&ICG_code_short..csv"
                                   replace;
                               run;
                   proc export data=test.orig_&ICG_code_short dbms=csv
                                   outfile="&outdir/orig_&ICG_code_short..csv"
                                   replace;
                               run;
                   %put ERROR: Entries were not deleted for &ICG_code;
                   %put ------------------------------;
                   %put Unexpected results indicating that entries were not deleted;
                   %put Check updated_&ICG_code_short and orig_&ICG_code_short in out_17 to see what &ICG_code entries exist that should have been deleted;
                   %put ------------------------------;
             %end;
        %else %do;
            %put --------------------------------------------------------;
            %put TEST_PASSES: CORRECT ENTRIES WERE DELETED;
            %put --------------------------------------------------------;
           %end;
     %end;

%mend;

%ifrs17_delete_check(slam_lasr_library_name=mock, outdir=%sysfunc(pathname(work)),
    testdir=%sysfunc(pathname(work)), table_name=custom_sl_journal_flat,
    ICG_code="ICG_LIFE", ICG_code_short=life, delete='N');
