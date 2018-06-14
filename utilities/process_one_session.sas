/*
Calculate the ISAWG and save the residuals
*/

/* Define libnames */
libname db_ca meta library = "ISPWarehouse_CandidateAssessment";
libname db_s  meta library = "ISPWarehouse_Session";
libname db_qp meta library = "ISPWarehouse_QuestionPapers";
libname db_sd meta library = "ISPWarehouse_StaticData";
libname db_rs meta library = "ISPWarehouse_Research";


/* set up path to find the data and macros*/
%let datapath = E:\SASData\CA_ScheduledJobs\ARD_InstantSummaryOfAchievement\;
LIBNAME refdata "&datapath.\Data\";

%let filepath = E:\SASDATA\CA_ScheduledJobs\ARD_InstantSummaryOfAchievement\Code;
FILENAME funs "&filepath.";

/*%include funs (macro_process_sessions);*/
%include funs (macro_find_linked_sets);
/*%include funs (macro_process_linked_sets);*/
%include funs (macro_calculate_starting_parameters);
/*%include funs (macro_calculate_isawg);*/

%let uts = E:\SASDATA\CA_ScheduledJobs\ARD_InstantSummaryOfAchievement\Utilities;
FILENAME utils "&uts";

%include utils (process_one_session);
%include utils (macro_process_linked_sets_with_residual);
%include utils (macro_calculate_isawg_with_residual);

%let SessionID = 3223;
%let Spk = 1701;
%let CommonCandidates = 20;
%let iterations = 2000;
%let convergencecriterion = 0.0001;


/* create output table */
libname out "\\filestorage\AsmntDir\RD\Internal\Active Projects\2017-18\RP17-18_D3_Application_of_ISAWG_to_Marker_Monitoring\data";

proc sql;
create table out.ISAWG_&SessionID 
(
    SessionPartitionKey int,
    SessionID int,
    UCINumber char(20),
    CentreNumber char(6),
    CandidateNumber int,
    SessionAssessmentComponentID int,
    LinkSet int,
    Alpha float(8),    
    Beta float(8),
    NComps int,
    UsedMarks float(8),
    ISAWG float(8),
    EISAWG float(8),
    RESID2 float (8),
    ISAWG_run_time date format datetime22.3
);
quit;

        /*
        1) Get component data 

        Just get SessionAssessmentComponentID, UCINumber and UnscaledMarks for relevant components 
        */

        /* 
        Get SessionAssessmentComponentIDs for the session of interest
        */
        proc sql NOPRINT;
            CREATE TABLE work.sacs AS
                SELECT SessionAssessmentComponentID,
                    AssessmentComponentID
                FROM db_s.SessionAssessmentComponents 
                    WHERE SessionPartitionKey = &spk
                        AND sessionid = &sessionID
                    ORDER BY SessionAssessmentComponentID;
        quit;

        /* 
        Put SessionAssessmentComponentIDs into a macro variable 
        */
        %let SACList = .;

        proc sql NOPRINT;
            SELECT DISTINCT SessionAssessmentComponentID 
                INTO :SACList separated by " "
                    FROM work.sacs
            ;
        quit;

        %put Running SessionAssessmentComponentIDs (&SACList);

        PROC SQL;
            CREATE TABLE WORK.marks AS 
                SELECT DISTINCT t1.SessionAssessmentComponentID, 
                    t1.UciNumber, 
                    t1.CandidateNumber, 
                    t1.CentreNumber, 
                    t1.UnscaledMarks
                FROM db_ca.CandidateComponentResults t1, db_s.SessionAssessmentComponents t2
                    WHERE (t1.SessionPartitionKey = t2.SessionPartitionKey 
                        AND t1.SessionAssessmentComponentID = t2.SessionAssessmentComponentID) 
                        AND (t1.SessionPartitionKey = &spk 
                        AND t1.UnscaledMarks NOT IS MISSING 
                        AND t2.SessionID = &SessionID)
                    ORDER BY t1.SessionAssessmentComponentID;
        QUIT;

        /*
        2) Find the linkedsets (linked by &CommonCandidates common candidates)
        */
 

        %put Running the find_linked_sets macro using &CommonCandidates common candidates;

        %find_linked_sets(marks, &CommonCandidates, AllLinkSets1);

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
                from marks, keepsacs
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
            SessionPartitionKey = &spk;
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

        %process_linked_sets_with_residual;

        proc datasets nolist;
            delete sacs marks marks2 alllinksets1 linksacfreqs keeplinks keepsacs allisawgs;
            quit;
