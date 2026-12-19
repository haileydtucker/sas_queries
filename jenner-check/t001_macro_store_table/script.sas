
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

/* ---- the macro from ifrs17_store_table.sas ---- */
%macro store_table(library_name= ,
table_name=, testdir=, ICG_code = , ICG_code_short = , EOP_check = N);
    %rsk_mkdirs_and_verify(&testdir.);

    libname SLAMLSR "%sysfunc(pathname(work))";
    libname test "&testdir";

    %if &EOP_check = N
    %then %do;
    proc sql;
        create table test.orig_&ICG_code_short as
    select min(ACCOUNTING_EVENT_TK) as ACCOUNTING_EVENT_TK, ASOFDATE, GL_ACCOUNT_ID, INSURANCE_CONTRACT_GROUP_ID from SLAMLSR.&table_name
    where INSURANCE_CONTRACT_GROUP_ID contains &ICG_code;
    %let resultcount=&sqlobs;
        quit;
    %end;
    %else %do;
    proc sql;
        create table test.orig_&ICG_code_short as
    select min(ACCOUNTING_EVENT_TK) as ACCOUNTING_EVENT_TK, ASOFDATE, GL_ACCOUNT_ID, INSURANCE_CONTRACT_GROUP_ID from SLAMLSR.&table_name
    where INSURANCE_CONTRACT_GROUP_ID contains &ICG_code and ENTRY_TYPE_CD = 'ERECLASS';
    %let resultcount=&sqlobs;
        quit;
    %end;

    proc sql;
        create table test.tk_extract_&ICG_code_short as
    select ACCOUNTING_EVENT_TK from test.orig_&ICG_code_short;
        quit;

    proc export data=test.tk_extract_&ICG_code_short dbms=csv
        outfile="&testdir/tk_extract_&ICG_code_short..csv"
        replace;
    run;

    %if &resultcount = 0
    %then %do;
                   %put ERROR: No entries existed for given requirements;
               %end;
            %else %do;
                   %put --------------------------------------------------------;
                   %put TEST_PASSES: Expected entries are available;
                   %put --------------------------------------------------------;
               %end;

%mend;

%store_table(library_name=mock, table_name=custom_sl_journal_flat,
    testdir=%sysfunc(pathname(work)), ICG_code="ICG_LIFE", ICG_code_short=life);

proc print data=test.orig_life; run;
