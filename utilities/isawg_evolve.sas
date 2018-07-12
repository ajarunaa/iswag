%let SessionPartitionKey = 1701;
%let spk=&SessionPartitionKey;
%let SessionID = 3223;

libname db_ca meta library="ISPWarehouse_CandidateAssessment";
libname db_s meta library="ISPWarehouse_Session";

/* Read in ISAWG macros */
%let filepath = E:\SASDATA\CA_ScheduledJobs\ARD_InstantSummaryOfAchievement\Code;
FILENAME funs "&filepath.";

%include funs (macro_process_sessions);
%include funs (macro_find_linked_sets);
%include funs (macro_process_linked_sets);
%include funs (macro_calculate_starting_parameters);
%include funs (macro_calculate_isawg);

%let datapath = E:\SASData\CA_ScheduledJobs\ARD_InstantSummaryOfAchievement\;
LIBNAME refdata "&datapath.\Data\";


* Get CandidateComponentResults for a whole session;
proc sql noprint;
    create table CandidateComponentResults as
    select
        ccr.SessionAssessmentComponentID,
        ccr.UciNumber,
        ccr.CandidateNumber,
        ccr.CentreNumber,
        ccr.UnscaledMarks,
        ccr.ModDateTime,
        ccr.ETLLoadTimeCreated,
        ccr.ETLLoadTimeLastUpdated
    from db_ca.CandidateComponentResults ccr,
        db_s.SessionAssessmentComponents sac
    where ccr.SessionPartitionKey = sac.SessionPartitionKey
        and ccr.SessionAssessmentComponentID = sac.SessionAssessmentComponentID

        and sac.SessionPartitionKey = &SessionPartitionKey
        and sac.SessionID = &SessionID
        and ccr.UnscaledMarks not is missing
    ;
quit;

* Get CandidateComponentResults for a whole session;
proc sql noprint;
    create table CandidateComponentResults_Hist as
    select
        ccr.SessionAssessmentComponentID,
        ccr.UciNumber,
        ccr.CandidateNumber,
        ccr.CentreNumber,
        ccr.UnscaledMarks,
        ccr.ModDateTime,
        ccr.ETLLoadTimeCreated,
        ccr.ETLLoadTimeLastUpdated
    from db_ca.CandidateComponentResults_Hist ccr,
        db_s.SessionAssessmentComponents sac
    where ccr.SessionPartitionKey = sac.SessionPartitionKey
        and ccr.SessionAssessmentComponentID = sac.SessionAssessmentComponentID

        and sac.SessionPartitionKey = &SessionPartitionKey
        and sac.SessionID = &SessionID
        and ccr.UnscaledMarks not is missing
    ;
quit;

* Combine them and sort by candidate and date;
data marks;
    set candidatecomponentresults_hist candidatecomponentresults;
    keep SessionAssessmentComponentID UciNumber CentreNumber CandidateNumber UnscaledMarks ETLLoadTimeLastUpdated;
run;
proc sort data=marks;
    by SessionAssessmentComponentID UciNumber ETLLoadTimeLastUpdated;
run;

* Output only if a new mark, or the mark has changed;
data marks_compare_prev;
    set marks;
    by SessionAssessmentComponentID UciNumber;

    prevmark = lag(UnscaledMarks);
    if first.UciNumber then prevmark = .;
run;
data marks_nodup;
    set marks_compare_prev;
    by SessionAssessmentComponentID UciNumber;
    if first.UciNumber or UnscaledMarks ne prevmark then output;
run;

* Distinct time points (ETL loads) in the dataset;
proc sql noprint;
    create table timepoints as
    select distinct ETLLoadTimeLastUpdated from marks_nodup;
quit;

* Data as at 1 Jul;
%let asatdate = '01JUL2017:01:42:09.793'dt;

proc sql noprint;
    create table dataasat as
    select SessionAssessmentComponentID, UciNumber, UnscaledMarks, ETLLoadTimeLastUpdated
    from marks_nodup2
    where ETLLoadTimeLastUpdated <= &asatdate
    group by SessionAssessmentComponentID, UciNumber
    having ETLLoadTimeLastUpdated = max(ETLLoadTimeLastUpdated)
        /* The most recent record if there are more than one */;
quit;