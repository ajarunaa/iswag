/**

New approach to ISAWG calculation:
**1) Get components within a session and spk;

**2) Find linked sets (increase minimum size for inclusion from 10 to 20 - just for speed);

**3) Loop through linked sets that have more than one component...
**4) Use analytical kelly method to get starting values for alpha parameters;

**5) Use iterative method to get ISAWG;
**6) Save;

Tom Benton 
April 2018

****

Update to run as a scheduled job
Nicole Klir
April 2018
*/

/* Define libnames */
libname db_ca meta library = "ISPWarehouse_CandidateAssessment";
libname db_s  meta library = "ISPWarehouse_Session";
libname db_qp meta library = "ISPWarehouse_QuestionPapers";
libname db_sd meta library = "ISPWarehouse_StaticData";
libname db_rs meta library = "ISPWarehouse_Research";
libname db_adhoc meta library = "ISPWarehouse_Adhoc";

%let datapath = E:\SASData\CA_ScheduledJobs\ARD_InstantSummaryOfAchievement\;
LIBNAME refdata "&datapath.\Data\";

/* set up path to find the macros */
%let filepath = E:\SASDATA\CA_ScheduledJobs\ARD_InstantSummaryOfAchievement\Code;
FILENAME funs "&filepath.";

%include funs (Kelly_macro);
%include funs (Connected_components_macros);
%include funs (ISAWG_macro);
%include funs (macro_process_sessions);



/* Get the number of sessions to process */
proc sql noprint;
    select count(*) into :n_sessions trimmed from refdata.included_sessions
    where today() between StartDate and EndDate;
quit;

%put There are &n_sessions to process;

/* Abort if no sessions to process */

%macro abort_if_no_sessions;
    %if &n_sessions = 0 %then
        %do;
            %put WARNING: No sessions to process. Stopping execution.;
            endsas;
        %end;
%mend;
%abort_if_no_sessions;


%let n_sessions = &n_sessions;

proc sql noprint;
    select SessionID into :SessionID1 - :SessionID&n_sessions from refdata.included_sessions where today() between StartDate and EndDate;
    select SessionPartitionKey into :Spk1 - :Spk&n_sessions from refdata.included_sessions where today() between StartDate and EndDate;
quit;


%process_sessions;

