/**********************************************************************
/* Code to generate TCB's Instant Summary of Achievement without Grades
/* In progress....   

Need to make schedulable
Run on UAT (incl create table on UAT)
Once this is ok then promote to PRD
Backfill with data from previous sessions
 
***********************************************************************/

/*remove this line later....*/
proc datasets lib=work kill noprint;
quit;

* Define libnames;
* Assign a temporary libname for development work;
* Store data to my SAS folder for now;

libname nk "\\spsasap002\SASDATA_prd\ARD\UserFolders\klirni";

libname db_ca meta library = "ISPWarehouse_CandidateAssessment";
libname db_s  meta library = "ISPWarehouse_Session";
libname db_qp meta library = "ISPWarehouse_QuestionPapers";
libname db_sd meta library = "ISPWarehouse_StaticData";
libname db_rs meta library = "ISPWarehouse_Research";

* Define session partitionkey and sessionid for which code should be run;
%let spk=1502;
%let sessid=5810;

* Set date to identify datasets;
%let date=%sysfunc(date(), date9.);
%put &date;

* Get session assessment component ids of interest;
/*Added line to get Assessment Component ID to merge later*/

proc sql NOPRINT;
    CREATE TABLE sacs AS
        SELECT    SessionAssessmentComponentID,
            AssessmentComponentID
        FROM db_s.SessionAssessmentComponents 
            WHERE SessionPartitionKey=&spk
                AND sessionid=&sessid
            ORDER BY SessionAssessmentComponentID;
quit;


* Put SessionAssessmentComponentIDs into a macro variable;

%let SACList=.;

proc sql NOPRINT;
    SELECT DISTINCT SessionAssessmentComponentID 
        INTO :SACList separated by " "
            FROM sacs
    ;
quit;

%put (&SACList);


**Just get SessionAssessmentComponentID, UCINumber and UnscaledMarks for relevant components;

proc sql NOPRINT;
    CREATE TABLE comps0 AS  
        SELECT SessionAssessmentComponentID, 
            UCINumber, 
            UnscaledMarks,
            count(UnscaledMarks) AS npupincomp 
        FROM db_ca.CandidateComponentResults 
            WHERE SessionPartitionKey=&spk AND UnscaledMarks ne .
                AND SessionAssessmentComponentID 
                IN (&SACList)
            GROUP BY SessionAssessmentComponentID
                ORDER BY SessionAssessmentComponentID
    ;
quit;

/* Calculate the percentages of grades received by assessmentcomponentid*/
/* Need to set a condition for where the isawgs are only calculated when 
   a certain percentage of grades are in */
PROC SQL;
    CREATE TABLE calcpcgradesin AS 
        SELECT t1.UciNumber, 
            t1.SessionID, 
            t1.SessionPartitionKey, 
            t1.AssessmentCode, 
            t1.AssessmentVersionNumber, 
            t1.BusinessStreamID, 
            t1.OptionCode, 
            t2.AssessmentComponentID, 
            t2.ComponentID, 
            t3.SessionAssessmentComponentID, 
            t3.unscaledmarks,
            t3.AbsentInd,
            count (t1.ucinumber) AS entries,
            count (t3.unscaledmarks) AS grades, 
            count (t3.absentind) AS absent, 
            (count (t1.ucinumber) - count (t3.absentind)) as entries_absent,         
            ((calculated grades)/(calculated entries_absent))*100 as pc_grades
        FROM db_ca.CandidateAssessmentEntries t1 
            LEFT JOIN db_qp.AssessmentComponents t2 ON (t1.AssessmentCode = t2.AssessmentCode) 
            LEFT JOIN db_ca.CandidateComponentResults t3 ON (t1.UciNumber = t3.UciNumber) 
                INNER JOIN db_s.SessionAssessmentComponents t5 ON (t2.AssessmentComponentID = t5.AssessmentComponentID) 
                    AND (t3.SessionAssessmentComponentID = t5.SessionAssessmentComponentID) 
                    AND t1.IsDeletedFromSource ne 1 
                WHERE t1.sessionid=&sessid 
                    GROUP BY t2.assessmentcomponentid;
QUIT;

/* nk checks */
 proc freq data=calcpcgradesin order= freq;
tables pc_grades / out=nk.freqs&date;
run;



***Only keep components done by at least 10 pupils;
data comps0;
    set comps0;
    where npupincomp>=10;
run;

**Make a file of initial parameter estimates;
**(alternatively could use existing ones if these were stored);
data startpars;
    set sacs;
    alpha=0;
    beta=1;
    keep SessionAssessmentComponentID alpha beta;
run;

**Macro to initialise and iterate through alternating regressions for a given data set of component scores;
**This datsset must contain UnscaledMarks, SessionAssessmentComponentID (qualid), UCINumber (pupilid);
**inputs to macro are 
    the initial data set to work on, 
    where to save the file of pupil ISAWGs,
    where to save the file of parameter estimates
    and where to save the file including external isawgs;

/****to track length of time taken to converge*/
%let s = %sysfunc(datetime());

%macro iterate (dset, isawgfile, coeffile, eisawgf);
    **STANDARDISE UNSCALED MARKS SO ALTERNATING REGRESSION WILL NOT GIVE MORE WEIGHT TO 
    COMPONENTS WITH BIGGER SDS;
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

    *Standardise the marks;
    data comps;
        set comps;
        UnscaledMarks=(UnscaledMarks-rawmean)/rawsd;
    run;

    *Merge in starting parameters;
    data comps;
        merge comps (in=a) startpars (in=b);
        by SessionAssessmentComponentID;

        if a and b;
    run;

    **Set up convergence criteria data set;
    data converge;
        iters=0;
        R2chg=1;
        stop=0+(R2chg<0.00001);

        if iters>=200 then
            stop=1;
    run;

    proc sql noprint;
        select stop into :stop from converge;
    quit;

    %DO %WHILE (&stop<1);

        ***REGRESSION 1 FOR EACH PUPIL AND SET ABILITIES TO EQUAL REGRESSION COEFFICIENTS;
        **Regression in SQL;
        proc sql noprint;
            create table comps1 as 
                select a.*, ((bybar-babar)/bbbar) as isawg
                    from (select UCINumber, 
                        SessionAssessmentComponentID, 
                        UnscaledMarks, mean(UnscaledMarks*beta) as bybar, 
                        mean(beta*alpha) as babar, 
                        mean (beta*beta) as bbbar 
                    from comps group by UCINumber) a

                    order by SessionAssessmentComponentID;
        quit;

        ***REGRESSION 2 FOR EACH SessionAssessmentComponentID AND SET LOADINGS TO EQUAL REGRESSION COEFFICIENTS;
        **Regression in SQL;
        proc sql noprint;
            create table comps2 as 
                select a.*, 
                    ((yxbar-ybar*xbar)/(x2bar-xbar*xbar)) as beta, 
                    (ybar-xbar*(yxbar-ybar*xbar)/(x2bar-xbar*xbar)) as alpha
                from 
                    (
                select UCINumber, 
                    SessionAssessmentComponentID, 
                    UnscaledMarks, 
                    isawg, 
                    mean(UnscaledMarks*isawg) as yxbar, 
                    mean(UnscaledMarks) as ybar, 
                    mean(isawg) as xbar, 
                    mean(isawg*isawg) as x2bar
                from comps1 
                    group by SessionAssessmentComponentID
                    ) a
                        order by UCINumber;
        quit;

        **Reinitialise;
        data comps;
            set comps2;
            resid2=(UnscaledMarks-alpha-beta*isawg)**2;
        run;

        **Update convergence info;
        proc means data=comps sum;
            var resid2;
            output out=ssq(drop=_type_ _freq_) sum=ssq;
        run;

        *current convergence if ssq reduces by less than 0.01% or if already done 200 iterations;
        data converge;
            merge converge ssq;
            iters=iters+1;

            if iters>1 then
                R2chg=(last-ssq)/last;
            last=ssq;
            stop=0+(R2chg<0.0001);

            if iters>=200 then
                stop=1;
            drop ssq;
        run;

        proc sql noprint;
            select stop into :stop from converge;
        quit;

    %END;

    **Update ISAWG one final time and store things needed to calculate external ISAWG;
    proc sql noprint;
        create table &eisawgf as 
            select a.*, 
                ((bybar-babar)/bbbar) as isawg
            from (
                select UCINumber, 
                    SessionAssessmentComponentID, 
                    UnscaledMarks, 
                    beta, 
                    alpha, 
                    mean(UnscaledMarks*beta) as bybar, 
                    mean(beta*alpha) as babar, 
                    mean (beta*beta) as bbbar,
                    count(beta) as ncomps 
                from comps where beta ne . 
                    group by UCINumber
                ) a
                    order by SessionAssessmentComponentID;
    quit;

    *calculate external isawgs;
    data &eisawgf;
        set &eisawgf;

        *calculate bits contributing to external isawg;
        if ncomps>1 then
            bybarA=(ncomps*bybar-UnscaledMarks*beta)/(ncomps-1);

        if ncomps>1 then
            babarA=(ncomps*babar-alpha*beta)/(ncomps-1);

        if ncomps>1 then
            bbbarA=(ncomps*bbbar-beta*beta)/(ncomps-1);

        *calculate the external isawg itself;
        if ncomps>1 then
            Eisawg=((bybarA-babarA)/bbbarA);
    run;

    **Standardise isawgs and adjust component parameters (and external isagws) accordingly;
    proc means data=&eisawgf noprint nway;
        class UCINumber;
        var isawg;
        output 
            out=mab(drop=_type_ _freq_) 
            mean=isawg 
            n=ncomp;
    run;

    proc means data=mab mean std noprint;
        var isawg;
        output 
            out=meanab(drop=_type_ _freq_) 
            mean=mab 
            std=sdab;
    run;

    proc sql noprint;
        select mab into :mab from meanab;
    quit;

    proc sql noprint;
        select sdab into :sdab 
            from meanab;
    quit;

    data &eisawgf;
        set &eisawgf;
        isawg=(isawg-&mab)/&sdab;
        eisawg=(eisawg-&mab)/&sdab;
        alpha=alpha+beta*&mab;
        beta=beta*&sdab;
    run;

    **Check correlation between internal and external isawg;
    proc corr data=&eisawgf;
        var isawg Eisawg;
    run;

    **save a file of isawgs and check this has the correct mean and SD;
    proc means data=&eisawgf noprint nway;
        class UCINumber;
        var isawg;
        output 
            out=&isawgfile(drop=_type_ _freq_) 
            mean=isawg 
            n=ncomp;
    run;

    proc means data=&isawgfile;
        var isawg;
    run;

    **Check alpha and betas reflect correct regression parameters;
    data &eisawgf;
        set &eisawgf;
        predictions=alpha+beta*isawg;
    run;

    proc reg data=&eisawgf;
        model UnscaledMarks=predictions;
    run;

    **coefficients may not be exactly 0 and 1 as the isawg is the last thing that was updated rather than alpha and beta;
    **should be (very) close however;
    ***display the beta and m coefficients;
    proc sort data=&eisawgf(keep=SessionAssessmentComponentID alpha beta) out=&coeffile nodupkey;
        by SessionAssessmentComponentID;
    run;

    proc print data=&coeffile;
        var SessionAssessmentComponentID alpha beta;
    run;

    data &eisawgf (rename =(UsedMarks = UnscaledMarks));
        set &eisawgf;
        keep BusinessStreamID SessionPartitionKey SessionID UCINumber SessionAssessmentComponentID UsedMarks alpha beta isawg ncomps eisawg isawg_run_time;
        isawg_run_time = datetime();
        SessionPartitionKey = &spk;
        SessionID = &sessid;
        
    run;

    proc sort data=&eisawgf out=&eisawgf;
        by UCINumber SessionAssessmentComponentID;
    run;

%mend;

**Run the macro;
%iterate(comps0, pupisawgs, saccoefs, CompsWithIsawg);

* Note how long took to converge;
%let f = %sysfunc(datetime());


*Put convergence time into a dataset;
data nk.isawg_conv_time&date;
    seconds=intck('second', &s, &f);
    start=put(&s, datetime21.2);
    finish=put(&f, datetime21.2);
run;

*Write compswithisawg dataset to ISP warehouse research.ISAWG;

/* First delete exisiting records */
    proc sql;
        delete from db_rs.ISAWG
            where sessionID = &SessID and SessionPartitionKey = &spk;
            quit;

    proc sql;
    insert into db_rs.ISAWG (SessionPartitionKey,
                SessionID,
                UCINumber, 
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

data nk.CompsWithIsawg&date;
    set CompsWithIsawg;
run;

data nk.saccoefs&date;
    set saccoefs;
run;

data nk.pupisawgs&date;
    set pupisawgs;
run;

/**** create data set with store of isawgs for each pupil ****/

/*- probably want column here  which gives the date of the run where the
 isawg for each pupil is stored*/
/*Pupisawgs is a store of isawgs by UCINumber, also gives the number of components
based on */

/*data ;*/
/* set pupisawgs;*/
/* date= sys.date();*/
/* output temp.pupisawgs.date();*/
/*run;*/

/* Create table which stores the estimates of alpha and beta from the previous run - then 
  feed these into the code for the next run */

/**** Create data set with info on convergence ****/
/* Include */
/* Execution ID*/
/* Number of marks available */
/* ???? */
/* Time taken to converge */

/*TS code to get sequential ID*/
 /* Get MM run id */
 /*  proc sql noprint;
   select max(MM_run_id) into :prev_runid from db_res.MarkerMon_CM_ExecutionLog;
   quit;
   %if %eval(&prev_runid=.) %then %let prev_runid=0;
   %let mm_runid=%eval(&prev_runid+1);
   %put &mm_runid;*/

/*TS code to create dataset and then append it */
/*
data status;
MM_run_id=&MM_runid;
MM_run_time=symgetn('mstarttime');
ODS_ETLLoadIDLastUpdated_QPIG=&m_etlloadid;
ODS_ETLLoadTimeLastUpdated_QPIG=&m_etlloadtime;
SessionPartitionKey=&mSessionPartitionKey;
SessionID=&mSessionID;
end_time=symgetn('mendtime');
process_time=end_time-MM_run_time; * in seconds;

n_batches=symgetn('number_batches');
n_live_mark=symgetn('n_live_mark');
n_live_agg=symgetn('n_live_agg');
n_seed_mark=symgetn('n_seed_mark');
n_def_mark=symgetn('n_def_mark');
distinct_markers=symgetn('distinct_markers');
distinct_sac=symgetn('distinct_sac');
complete_batches=symgetn('complete_batches');
new_compl_batches=symgetn('n_new_c_batch');

format MM_run_time end_time ODS_ETLLoadTimeLastUpdated_QPIG DATETIME22.3;

output;
run;

%macro append_status;
* Add the figures for the latest run to the status table;
%if %eval(&mLogtodb=1) %then %do;
    libname db_write meta library="ISPWarehouse_Research"; 
    proc append base=db_Write.MarkerMon_CM_ExecutionLog data=status;
    run;
%end;
%mend;
%append_status;

*/

/* START HERE - Trying to get the right cands into entries */

PROC SQL NOPRINT;
   SELECT DISTINCT AssessmentCode 
      INTO :aCode separated by '","'
      FROM db_ca.CandidateAssessmentEntries
      WHERE SessionID = 5810;
QUIT;

PROC SQL;
   CREATE TABLE WORK.entries AS 
   SELECT t1.UciNumber, 
          t1.SessionID, 
          t1.SessionPartitionKey, 
          t1.AssessmentCode, 
          t1.AssessmentVersionNumber, 
          t1.BusinessStreamID, 
          t1.OptionCode, 
          t1.CentreNumber, 
          t1.CandidateNumber, 
          t1.PreviousCandidateNumber, 
          t1.PreviousCentreNumber, 
          t1.PrivateCandidateIndicator, 
          t1.ETLLoadIDCreated, 
          t1.ETLLoadIDLastUpdated, 
          t1.ETLLoadTimeCreated, 
          t1.ETLLoadTimeLastUpdated, 
          t1.ModDatetime, 
          t1.IsDeletedFromSource, 
          t1.CampaignID, 
          t1.CentrePartCode, 
          t1.SchoolID
      FROM db_ca.CandidateAssessmentEntries t1
      WHERE t1.SessionID = 5810
      ORDER BY AssessmentCode, AssessmentVersionNumber, OptionCode;
QUIT;

/* the above gives, per cand assesscode, assessversno, option code*/

/* Now need to get which components relate to these entries:
Option components table gives assesscode, assessversno, option code and components*/
/*%put(&asscode);*/

PROC SQL;
    CREATE TABLE key AS
        SELECT AssessmentCode,
            AssessmentVersionNumber,
            OptionCode,
            ComponentID
        FROM db_qp.OptionComponents
            WHERE AssessmentCode IN ("&aCode.")
        ORDER BY AssessmentCode, AssessmentVersionNumber, OptionCode, ComponentID;
QUIT;

/* Now need to merge on the key of option code to components to table entries */
/* to give complete list of entries which can then be compared against the dataset */
/* which has grades in - hopefully will give a better indication of the % of
/* grades received */

data compEntries;
merge entries  key ;
by AssessmentCode AssessmentVersionNumber OptionCode;

run;

proc sort data=compEntries;
by UCINumber  AssessmentCode AssessmentVersionNumber OptionCode ComponentID;
run;

**Just get SessionAssessmentComponentID, UCINumber and UnscaledMarks for relevant components;

proc sql NOPRINT;
    CREATE TABLE comps0 AS  
        SELECT SessionAssessmentComponentID, 
            UCINumber, 
            UnscaledMarks,
            count(UnscaledMarks) AS npupincomp 
        FROM db_ca.CandidateComponentResults 
            WHERE SessionPartitionKey=&spk AND UnscaledMarks ne .
                AND SessionAssessmentComponentID 
                IN (&SACList)
            GROUP BY SessionAssessmentComponentID
                ORDER BY SessionAssessmentComponentID
    ;
quit;
*/