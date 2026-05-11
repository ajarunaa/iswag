/**

Master program to calculate the ISAWG for multiple sessions.

Implemented in April 2018, following new requirements to calculate the ISAWG for linked sets of components.

Code written by Tom Benton and adapted by Nicole Klir to run as a scheduled job.



The new approach to the ISAWG calculation is as follows:

1) Get components within a session and spk (%process_sessions)

2) Find linked sets (increase minimum size for inclusion from 10 to 20 - just for speed)(%find_linked_sets)

3) Loop through linked sets that have more than one component (%process_linked_sets)

4) Use the analytical Kelly method to get starting values for alpha parameters (%calculate_starting_parameters)

5) Use iterative method to get ISAWG (%calculate_isawg)

6) Save data to the warehouse (%process_sessions)


*/

/* Define libnames */
/*libname db_ca meta library = "ISPWarehouse_CandidateAssessment";*/
/*libname db_s  meta library = "ISPWarehouse_Session";*/
/*libname db_qp meta library = "ISPWarehouse_QuestionPapers";*/
/*libname db_sd meta library = "ISPWarehouse_StaticData";*/
libname db_rs meta library = "ISPWarehouse_Research";
libname db_ca meta library = "UAT_ISPWarehouse_CandidateAssessment";
libname db_s  meta library = "UAT_ISPWarehouse_Session";
libname db_qp meta library = "UAT_ISPWarehouse_QuestionPapers";
libname db_sd meta library = "UAT_ISPWarehouse_StaticData";

/* set up path to find the data and macros*/
%let datapath = E:\SASData\CA_ScheduledJobs\ARD_InstantSummaryOfAchievement\;
LIBNAME refdata "&datapath.\Data\";

%let filepath = E:\SASDATA\CA_ScheduledJobs\ARD_InstantSummaryOfAchievement\Code;
FILENAME funs "&filepath.";

%include funs (macro_process_sessions);
%include funs (macro_find_linked_sets);
%include funs (macro_process_linked_sets);
%include funs (macro_calculate_starting_parameters);
%include funs (macro_calculate_isawg);

/* Read text file with Included Sessions */
proc import file="&datapath.\data\IncludedSessions.txt"
    out=refdata.included_sessions
    dbms=tab
    replace;
run;

data refdata.included_sessions;
set refdata.included_sessions;
where today() >= StartDate and today() <= EndDate;
run;

/* Get the number of sessions to process */
proc sql noprint;
    select count(*) into :n_sessions trimmed from refdata.included_sessions
    where today() between StartDate and EndDate;
quit;

%put There are &n_sessions sessions to process;

/* Abort if no sessions to process */
%macro abort_if_no_sessions;
    %if &n_sessions = 0 %then
        %do;
            %put WARNING: No sessions to process. Stopping execution.;
            endsas;
        %end;
%mend;
%abort_if_no_sessions;

/* get the sessions and sessionpartitionkeys into a series of macro variables to iterate through */
%let n_sessions = &n_sessions;

proc sql noprint;
    select SessionID into :SessionID1 - :SessionID&n_sessions from refdata.included_sessions where today() between StartDate and EndDate;
    select SessionPartitionKey into :Spk1 - :Spk&n_sessions from refdata.included_sessions where today() between StartDate and EndDate;
    select coversheet into :coversheet1 - :coversheet&n_sessions from refdata.included_sessions where today() between StartDate and EndDate;
quit;


%process_sessions;

