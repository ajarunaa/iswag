/*
Calculates the externalise ISAWG excluding a user-specified list of assessment components to exclude
Cara Crawford and Tom Benton
22 September 2016

@param spk the session partition key
@param sessid the session id
@param exccodes a space separated list of SessionAssessmentComponentIDs to exclude
@param outfile the name of the dataset in which to store the results
*/
%macro eisawg(spk, sessid, exccodes, outfile);

    libname A_CA meta library="ISPWarehouse_CandidateAssessment";
    libname A_S meta  library= "ISPWarehouse_Session";
    libname A_QP meta library="ISPWarehouse_QuestionPapers";
    libname A_SD meta library="ISPWarehouse_StaticData";
    libname A_RS meta library="ISPWarehouse_Research";

    **Find sacids to be excluded;
    proc sql noprint;
        create table sacs as
            select    sacs1.sessionassessmentcomponentid as SessionAssessmentComponentID,acomps.AssessmentCode,acomps.componentid
                from A_S.SessionAssessmentComponents sacs1,A_QP.AssessmentComponents acomps
                    where sacs1.sessionpartitionkey=&spk 
                        and sacs1.sessionid=&sessid
                        and sacs1.assessmentcomponentid=acomps.assessmentcomponentid
                        /*LIST COMPONENTS TO EXCLUDE FROM THE ISAWG BELOW*/

        /*LIST COMPONENTS TO EXCLUDE FROM THE ISAWG BELOW*/
        /*LIST COMPONENTS TO EXCLUDE FROM THE ISAWG BELOW*/
        /*LIST COMPONENTS TO EXCLUDE FROM THE ISAWG BELOW*/
        and acomps.assessmentcode in (&exccodes)
        order by sessionassessmentcomponentid;
    quit;

    data comps0;
        set A_RS.ISAWG;
        where sessionpartitionkey=&spk and sessionid=&sessid;
        keep UCINumber SessionAssessmentComponentID UsedMarks Beta Alpha ISAWG EISAWG /*note marks are standardised in this data set*/;
    run;

    /*proc sort data=comps0;by pupid;run;*/
    proc sort data=comps0;
        by SessionAssessmentComponentID;
    run;

    ***SET OF COMPONENTS WITHOUT COMPONENTS TO EXCLUDE FLAGGED;
    data comps;
        merge comps0 (in=a) sacs (in=b);
        by SessionAssessmentComponentID;

        if a;
        inb=0;

        if b then
            inb=1;
    run;

    **Calculate ISAWG without component of choice;
    proc sql noprint;
        create table eisawg as select a.*, ((bybar-babar)/bbbar) as eisawg
            from (select SessionAssessmentComponentID, UCINumber, mean(UsedMarks*Beta) as bybar, mean(Beta*Alpha) as babar, mean (Beta*Beta) as bbbar,
                count(Beta) as ncomps 
            from comps where Beta ne . and inb=0 group by UCINumber) a
                order by SessionAssessmentComponentID;
    quit;

    proc sort data=eisawg (keep=UCINumber eisawg ncomps) nodupkey out=after;
        by UCINumber;
    run;

    data  &outfile;
        set after;
    run;

%mend;