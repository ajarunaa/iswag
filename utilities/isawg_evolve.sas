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

%let Iterations = 2000;
%let ConvergenceCriterion = 0.00010000;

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

%macro process_linked_sets_nodb(asatdate, outds);
    /* Macro based on process_linked_sets but not writing to the database */
    %do linkrow = 1 %to &nsets;
        proc sql noprint;
            select linkset into :currlink trimmed from keeplinks where row = &linkrow;
        quit;

        %put Running linkset loop for link &currlink;

        /*
        Main work of creating ISAWGs is here
        */
        data marks3;
            set marks2;
            where linkset = &currlink;
        run;

        %calculate_starting_parameters(marks3, sessionassessmentcomponentid, ucinumber, unscaledmarks, kellyres);

        data work.startpars;
            set kellyres;
            alpha = -NR;
            beta = 1;
            keep SessionAssessmentComponentID alpha beta;
        run;

        %calculate_isawg(marks3, pupisawgs, saccoefs, CompsWithIsawg);

        data allisawgs2;
            set allisawgs CompsWithISAWG (in = b);

            as_at_date = "&asatdate"dt;
            format as_at_date datetime22.3;


            if b then
                linkset = &currlink;
        run;

        proc append data=allisawgs2 base=&outds;
        run;


        proc datasets nolist;   
            delete kellyres startpars compswithisawg pupisawgs links: marks3;
        quit;

    %end;

%mend;

%macro calculate_isawg_as_at(marksds, asatdate, outds);

proc sql noprint;
    create table dataasat as
    select SessionAssessmentComponentID, UciNumber, CentreNumber, CandidateNumber,
        UnscaledMarks, ETLLoadTimeLastUpdated
    from &marksds
    where ETLLoadTimeLastUpdated <= "&asatdate"dt
    group by SessionAssessmentComponentID, UciNumber
    having ETLLoadTimeLastUpdated = max(ETLLoadTimeLastUpdated)
        /* The most recent record if there are more than one */;
quit;


       /*
        2) Find the linkedsets (linked by &CommonCandidates common candidates)
        */
        %let CommonCandidates = 20;
        %put Running the find_linked_sets macro using &CommonCandidates common candidates;

        %find_linked_sets(dataasat, &CommonCandidates, AllLinkSets1);

        proc freq data = alllinksets1 noprint;
            table Linkset / out = linksacfreqs;
        run;
        /*
        Get list of components we're actually interested in including:
        - only keep SACIDs with at least 20 people
        - only keep SACIDs within linked sets consisting of multiple assessments
        */
        proc sql noprint;
            create table keepsacs as
                select alllinksets1.SessionAssessmentComponentID, alllinksets1.linkset
                    from alllinksets1, linksacfreqs
                        where alllinksets1.linkset = linksacfreqs.linkset
                            and alllinksets1.linkset > 0 
                            and linksacfreqs.count > 1;
        quit;

        data keeplinks;
            set linksacfreqs;
            where linkset > 0 and count > 1;
        run;

        /*
        Count number of linked sets we need to work through
        */
        proc sql noprint;
            select count(linkset) into :nsets trimmed from keeplinks;
        quit;

        %put There are &nsets linksets to work through;

              /*
        Update the markdata and standardise marks
        Remove components with a standard deviation in scores of zero
        */
        proc sql noprint;
            create table marks2 as
                select marks.*, 
                    keepsacs.linkset, 
                    mean(marks.unscaledmarks) as mean1, 
                    std(marks.unscaledmarks) as std1
                from dataasat marks, keepsacs
                    where marks.sessionassessmentcomponentid = keepsacs.sessionassessmentcomponentid
                        group by marks.sessionassessmentcomponentid;
        quit;

        data marks2;
            set marks2;
            where std1 > 0;
            unscaledmarks = (unscaledmarks - mean1) / std1;
            drop mean1 std1;
        run;

        proc freq noprint data = marks2;
            table linkset;
        run;

        /*
        Initialise the ISAWG data variables
        */
        data allisawgs;
            retain UciNumber CandidateNumber CentreNumber SessionAssessmentComponentID;
            set marks2(obs = 1);
            keep ucinumber CandidateNumber centrenumber SessionAssessmentComponentID;
        run;

        data allisawgs;
            set allisawgs;
            beta = 1;
            alpha = 1;
            ncomps = 1;
            isawg = 1;
            eisawg = 1;
            isawg_run_time = 10000000;
            SessionPartitionKey = &SessionPartitionKey;
            SessionID = &sessionid;

            if beta < 0;
        run;

        /*
        3-6) Loop through linked sets and produce ISAWGs
        */
        data keeplinks;
            set keeplinks;
            row = _N_;
        run;

        %process_linked_sets_nodb(&asatdate, &outds);
        proc datasets nolist;
            delete sacs marks2 marks3 alllinksets1 linksacfreqs keeplinks keepsacs allisawgs dataasat;
        quit;
%mend;


libname db_ad meta library="ISPWarehouse_Adhoc";

/*
%calculate_isawg_as_at(marks_nodup, '01JUN2017:00:00'dt, db_ad.ISAWG_over_time);
%calculate_isawg_as_at(marks_nodup, '08JUN2017:00:00'dt, db_ad.ISAWG_over_time);
*/
data timepoints2;
set timepoints;
if ETLLoadTimeLastUpdated >= '15MAY2017:00:00'dt and ETLLoadTimeLastUpdated <= '17AUG2017:01:39:32.027'dt;
datestring = put(ETLLoadTimeLastUpdated, datetime19.0);
wday=weekday(datepart(ETLLoadTimeLastUpdated));
run;

data timepoints2;
set timepoints2;

if wday = 3
    /* Tuesdays*/
or datepart(ETLLoadTimeLastUpdated) = '21JUN2017'd;
    /* there was no run on 20 June */
run;

proc lua;
submit;
    local dsid = sas.open("work.timepoints2");
    for row in sas.rows(dsid)
    do
        local datestring=row.datestring;
        print('Processing for ', datestring)
        sas.submit 
        [[
           %calculate_isawg_as_at(marks_nodup, @datestring@, db_ad.ISAWG_over_time);
        ]]
    end
    sas.close(dsid)
endsubmit;
run;

