/*
ISAWG

Request from Tom Benton:
Test the effect of tightening the convergence criteria on both the 
parameters and the time taken to converge

Nicole Klir 
13/03/2018

*/

/*

Write data from these tests to tables in the Adhoc schema
*/
 
libname db_adhoc meta metaout=data library="ISPWarehouse_Adhoc"; 
libname db_rs meta library = "ISPWarehouse_Research";
libname db_ad meta library = "ISPWarehouse_Adhoc";
libname db_ca meta library = "ISPWarehouse_CandidateAssessment";


%let filepath = E:\SASData\CA_ScheduledJobs\ARD_InstantSummaryOfAchievement\;
LIBNAME refdata "&filepath.\Data\";

/* To first create the tables */
* Isawg_temp exists, but has the wrong number of columns;
proc sql;
delete * from db_ad.isawg_temp;
quit;

proc datasets lib = db_adhoc nolist;
    delete Isawg_temp;
quit;

proc metalib;
    omr (library = "ISPWarehouse_Adhoc");
    update_rule = (delete);
	 select (ISAWG_temp);
quit;

proc sql;
create table db_adhoc.ISAWG_temp 
(
    SessionPartitionKey int,
    SessionID int,
    UCINumber char(20),
    SessionAssessmentComponentID int,
    Alpha float(8),    
    Beta float(8),
    ncomps int,
    ISAWG float(8),
    EISAWG float(8),
    ISAWG_run_time date format datetime22.3,
	UsedMarks float(8),
	CandidateNumber int,
	CentreNUmber char(6)

);
quit;

proc sql;
create table db_adhoc.ISAWG_test_temp 
(
    SessionPartitionKey int,
    SessionID int,
    UCINumber char(20),
    SessionAssessmentComponentID int,
    Alpha float(8),    
    Beta float(8),
    ncomps int,
    ISAWG float(8),
    EISAWG float(8),
    ISAWG_run_time date format datetime22.3,
	UsedMarks float(8),
	CandidateNumber int,
	CentreNUmber char(6)

);
quit;


proc metalib;
 omr (library="ISPWarehouse_Adhoc" );
 update_rule=(delete);
 select (
     ISAWG_temp
	 ISAWG_test_temp
 );
run;

/*
Run ISAWG for the selected sessions

*/

/**********************************************************************
Code to generate TCB's Instant Summary of Achievement without Grades

Last updated 04/07/2016
Edited to allow to run for multiple sessions and to add CentreNumber and CandidateNumber to the table
***********************************************************************/

/* Define libnames */
libname db_ca meta library = "ISPWarehouse_CandidateAssessment";
libname db_s  meta library = "ISPWarehouse_Session";
libname db_qp meta library = "ISPWarehouse_QuestionPapers";
libname db_sd meta library = "ISPWarehouse_StaticData";
libname db_rs meta library = "ISPWarehouse_Research";

%let filepath = E:\SASData\CA_ScheduledJobs\ARD_InstantSummaryOfAchievement\;
LIBNAME refdata "&filepath.\Data\";

/* Set up the sessions to test */
/* Edit Cards with list of Sessions to be processed between particular dates */
data refdata.included_Sessions_test;
    format SessionID 5. SessionPartitionKey 4. Business_Stream $3. StartDate date9. EndDate date9.;
    input @1 SessionID :5.
        @7 SessionPartitionKey 4.
        @12 Business_Stream  $3.
        @16 StartDate date9. 
        @26 EndDate date9.;
    cards;
5774  1302 CIE 10NOV2016 01JUN2017
5792  1402 CIE 10NOV2016 01JUN2017
5804  1502 CIE 10NOV2016 01JUN2017
10526 1602 CIE 20MAR2017 07JUL2017
14126 1702 CIE 31MAY2017 21OCT2017
;
run;

/* Get the number of sessions to process */
proc sql noprint;
    select count(*) into :SessionCnt trimmed from refdata.included_sessions_test
/*    where today() between StartDate and EndDate*/
;
quit;

%put &sessioncnt;

/* Abort if no sessions to process */

%macro abort_if_no_sessions;
    %if &sessioncnt = 0 %then
        %do;
            %put WARNING: No sessions to process. Stopping execution.;
            endsas;
        %end;
%mend;
%abort_if_no_sessions;


/* macro which produces the data */

/**Macro to initialise and iterate through alternating regressions for a given data set of component scores
**This datsset must contain UnscaledMarks, SessionAssessmentComponentID (qualid), UCINumber (pupilid)
**inputs to macro are 
    the initial data set to work on, 
    where to save the file of pupil ISAWGs,
    where to save the file of parameter estimates
    and where to save the file including external isawgs */
%macro iterate (dset, isawgfile, coeffile, eisawgf);

    /* STANDARDISE UNSCALED MARKS SO ALTERNATING REGRESSION WILL NOT GIVE MORE WEIGHT TO 
    COMPONENTS WITH BIGGER SDS */
    proc sql noprint;
        create table comps as
            select     *,
                mean(UnscaledMarks) as rawmean, 
                std(UnscaledMarks) as rawsd, 
                count(UnscaledMarks) as nsac
            from  &dset 
                group by SessionAssessmentComponentID 
                    order by SessionAssessmentComponentID;
    quit;

   /* Standardise the marks */
    data work.comps;
        set comps;
        UnscaledMarks = (UnscaledMarks - rawmean) / rawsd;
    run;

   /* Merge in starting parameters */
    data work.comps;
        merge work.comps (in=a) work.startpars (in=b);
        by SessionAssessmentComponentID;

        if a and b;
    run;

    /* Set up convergence criteria data set */
    data work.converge;
        iters = 0;
        R2chg = 1;
        stop = 0 + (R2chg < 0.00001);

        if iters >= 200 then
            stop = 1;
    run;

    proc sql noprint;
        select stop into :stop from converge;
    quit;

    %DO %WHILE (&stop < 1);

        /***REGRESSION 1 FOR EACH PUPIL AND SET ABILITIES TO EQUAL REGRESSION COEFFICIENTS 
        Regression in SQL */
        proc sql noprint;
            create table comps1 as 
                select a.*, ((bybar - babar) / bbbar) as isawg
                    from (select UCINumber,
                        CandidateNumber,
                        CentreNumber, 
                        SessionAssessmentComponentID, 
                        UnscaledMarks, mean(UnscaledMarks * beta) as bybar, 
                        mean(beta * alpha) as babar, 
                        mean (beta * beta) as bbbar 
                    from comps group by UCINumber) a

                    order by SessionAssessmentComponentID;
        quit;

       /***REGRESSION 2 FOR EACH SessionAssessmentComponentID AND SET LOADINGS TO EQUAL REGRESSION COEFFICIENTS;
        **Regression in SQL */
        proc sql noprint;
            create table work.comps2 as 
                select a.*, 
                    ((yxbar - ybar * xbar) / (x2bar - xbar * xbar)) as beta, 
                    (ybar - xbar * (yxbar - ybar * xbar) / (x2bar - xbar * xbar)) as alpha
                from 
                    (
                select UCINumber, 
                        CandidateNumber,
                        CentreNumber,
                    SessionAssessmentComponentID, 
                    UnscaledMarks, 
                    isawg, 
                    mean(UnscaledMarks * isawg) as yxbar, 
                    mean(UnscaledMarks) as ybar, 
                    mean(isawg) as xbar, 
                    mean(isawg * isawg) as x2bar
                from comps1 
                    group by SessionAssessmentComponentID
                    ) a
                        order by UCINumber;
        quit;

        /**Reinitialise */
        data work.comps;
            set work.comps2;
            resid2 = (UnscaledMarks - alpha - beta * isawg) ** 2;
        run;

        /**Update convergence info */
        proc means data = work.comps sum;
            var resid2;
            output out = ssq(drop = _type_ _freq_) sum = ssq;
        run;

        /*current convergence if ssq reduces by less than 0.01% or if already done 200 iterations */
        data work.converge;
            merge work.converge work.ssq;
            iters = iters + 1;

            if iters > 1 then
                R2chg = (last - ssq) / last;
            last = ssq;
            stop = 0 + (R2chg < 0.0001);

            if iters >= 200 then
                stop = 1;
            drop ssq;
        run;

        proc sql noprint;
            select stop into :stop from work.converge;
        quit;

    %END;

    /**Update ISAWG one final time and store things needed to calculate external ISAWG */
    proc sql noprint;
        create table work.&eisawgf as 
            select a.*, 
                ((bybar - babar) / bbbar) as isawg
            from (
                select UCINumber, 
                    CandidateNumber,
                    CentreNumber,
                    SessionAssessmentComponentID, 
                    UnscaledMarks, 
                    beta, 
                    alpha, 
                    mean(UnscaledMarks * beta) as bybar, 
                    mean(beta * alpha) as babar, 
                    mean (beta * beta) as bbbar,
                    count(beta) as ncomps 
                from work.comps where beta ne . 
                    group by UCINumber
                ) a
                    order by SessionAssessmentComponentID;
    quit;

    /*calculate external isawgs */
    data work.&eisawgf;
        set work.&eisawgf;

        /*calculate bits contributing to external isawg */
        if ncomps > 1 then
            bybarA = (ncomps * bybar - UnscaledMarks * beta) / (ncomps - 1);

        if ncomps > 1 then
            babarA = (ncomps * babar - alpha * beta) / (ncomps - 1);

        if ncomps > 1 then
            bbbarA = (ncomps * bbbar - beta * beta) / (ncomps - 1);

        /*calculate the external isawg itself */
        if ncomps > 1 then
            Eisawg = ((bybarA - babarA) / bbbarA);
    run;

    /**Standardise isawgs and adjust component parameters (and external isagws) accordingly */
    proc means data = work.&eisawgf noprint nway;
        class UCINumber;
        var isawg;
        output 
            out = mab(drop = _type_ _freq_) 
            mean = isawg 
            n = ncomp;
    run;

    proc means data = mab mean std noprint;
        var isawg;
        output 
            out = meanab(drop = _type_ _freq_) 
            mean = mab 
            std = sdab;
    run;

    proc sql noprint;
        select mab into :mab from meanab;
    quit;

    proc sql noprint;
        select sdab into :sdab 
            from meanab;
    quit;

    data work.&eisawgf;
        set work.&eisawgf;
        isawg = (isawg - &mab) / &sdab;
        eisawg = (eisawg - &mab) / &sdab;
        alpha = alpha + beta * &mab;
        beta = beta * &sdab;
    run;

    /**Check correlation between internal and external isawg */
    proc corr data = work.&eisawgf;
        var isawg Eisawg;
    run;

    /**save a file of isawgs and check this has the correct mean and SD */
    proc means data = work.&eisawgf noprint nway;
        class UCINumber;
        var isawg;
        output 
            out = work.&isawgfile(drop = _type_ _freq_) 
            mean = isawg 
            n = ncomp;
    run;

    proc means data = work.&isawgfile;
        var isawg;
    run;

   /* **Check alpha and betas reflect correct regression parameters */
    data work.&eisawgf;
        set work.&eisawgf;
        predictions = alpha + beta * isawg;
    run;

    proc reg data = work.&eisawgf;
        model UnscaledMarks = predictions;
    run;

    /**coefficients may not be exactly 0 and 1 as the isawg is the last thing that was updated rather than alpha and beta
    **should be (very) close however
    ***display the beta and m coefficients */
    proc sort data = work.&eisawgf(keep = SessionAssessmentComponentID alpha beta) out = work.&coeffile nodupkey;
        by SessionAssessmentComponentID;
    run;

    proc print data = work.&coeffile;
        var SessionAssessmentComponentID alpha beta;
    run;

    data work.&eisawgf (keep =  SessionPartitionKey SessionID UCINumber CandidateNumber CentreNumber SessionAssessmentComponentID UsedMarks alpha beta isawg ncomps eisawg isawg_run_time);
        set work.&eisawgf (rename = (UnscaledMarks = UsedMarks));
        isawg_run_time = datetime();
        SessionPartitionKey = &spk;
        SessionID = &sessionid;     
    run;

    proc sort data = work.&eisawgf out = work.&eisawgf;
        by UCINumber SessionAssessmentComponentID;
    run;

%mend;


    proc sql noprint;
        select count(*) into :n_sessions 
        from refdata.included_sessions_test
/*        where today() between StartDate and EndDate;*/
    quit;

    %let n_sessions = &n_sessions;

    proc sql noprint;
        select SessionID into :SessionID1 - :SessionID&n_sessions from refdata.included_sessions_test /*where today() between StartDate and EndDate*/;
        select SessionPartitionKey into :Spk1 - :Spk&n_sessions from refdata.included_sessions_test /*where today() between StartDate and EndDate*/;
    quit;

/* Get Sessions to run for  and run the iterate macro for these */

%macro process_sessions(table);

    %do n_sessions = 1 %to &n_sessions;

    %let SessionID = &&SessionID&n_sessions;
    %let Spk = &&Spk&n_sessions;

    %put &sessionid;
    %put &spk;


/* Get session assessment component ids of interest for the session of interest*/
proc sql NOPRINT;
    CREATE TABLE work.sacs AS
        SELECT SessionAssessmentComponentID,
            AssessmentComponentID
        FROM db_s.SessionAssessmentComponents 
            WHERE SessionPartitionKey = &spk
                AND sessionid = &sessionID
            ORDER BY SessionAssessmentComponentID;
quit;


/* Put SessionAssessmentComponentIDs into a macro variable */
%let SACList = .;

proc sql NOPRINT;
    SELECT DISTINCT SessionAssessmentComponentID 
        INTO :SACList separated by " "
            FROM work.sacs
    ;
quit;

%put (&SACList);


/**Just get SessionAssessmentComponentID, UCINumber and UnscaledMarks for relevant components */
proc sql NOPRINT;
    CREATE TABLE work.comps0 AS  
        SELECT SessionAssessmentComponentID, 
            UCINumber,
            CandidateNumber,
            CentreNumber, 
            UnscaledMarks,
            count(UnscaledMarks) AS npupincomp 
        FROM db_ca.CandidateComponentResults 
            WHERE SessionPartitionKey = &spk AND UnscaledMarks ne .
                AND SessionAssessmentComponentID 
                IN (&SACList)
            GROUP BY SessionAssessmentComponentID
                ORDER BY SessionAssessmentComponentID
    ;
quit;


/***Only keep components done by at least 10 pupils */
data work.comps0;
    set work.comps0;
    where npupincomp >= 10;
run;

/* Make a file of initial parameter estimates
 (alternatively could use existing ones if these were stored)*/
data work.startpars;
    set work.sacs;
    alpha = 0;
    beta = 1;
    keep SessionAssessmentComponentID alpha beta;
run;


/* to track length of time taken to converge */
%let start_iterate = %sysfunc(datetime());



/**Run the macro */
%iterate(comps0, pupisawgs, saccoefs, CompsWithIsawg);

/* Note how long took to converge */
%let end_iterate = %sysfunc(datetime());

/* Put convergence time into a dataset */
data refdata.&table._conv_time_S&sessionID;
	sessionID = &sessionid;
    start = put(&start_iterate, datetime21.2);
    finish = put(&end_iterate, datetime21.2);
    conv_time_seconds = intck('second', &start_iterate, &end_iterate);
run;



/* Write compswithisawg dataset to ISP warehouse research.ISAWG */

/* First delete exisiting records */
    proc sql;
        delete from db_ad.&table
            where sessionID = &SessionID and SessionPartitionKey = &spk;
            quit;

    proc sql;
    insert into db_ad.&table (SessionPartitionKey,
                SessionID,
                UCINumber, 
                CandidateNumber,
                CentreNumber,
                SessionAssessmentComponentID,
                UsedMarks,
                alpha,
                beta,
                isawg,
                ncomps,
                eisawg,
                isawg_run_time)
        select 
                SessionPartitionKey,
                SessionID,
                UCINumber, 
                CandidateNumber,
                CentreNumber,
                SessionAssessmentComponentID,
                UsedMarks,
                alpha,
                beta,
                isawg,
                ncomps,
                eisawg,
                isawg_run_time
        from work.CompsWithIsawg
    ;
quit;

%end;
%mend process_sessions;

%process_sessions(isawg_temp);
%process_sessions(isawg_test_temp);