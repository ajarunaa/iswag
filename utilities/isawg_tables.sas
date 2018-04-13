
/* Create ISAWG table on ISP Warehouse Research */

libname db_write meta metaout=data library="ISPWarehouse_Research"; 
libname db_adhoc meta metaout=data library="ISPWarehouse_Adhoc"; 
libname db_rs meta library = "ISPWarehouse_Research";
libname db_ad meta library = "ISPWarehouse_Adhoc";
libname db_ca meta library = "ISPWarehouse_CandidateAssessment";


/* To first create the ISAWG table */

/*proc sql;*/
/*create table db_write.ISAWG */
/*(*/
/*    SessionPartitionKey int,*/
/*    SessionID int,*/
/*    UCINumber char(20),*/
/*    SessionAssessmentComponentID int,*/
/*    Alpha float(8),    */
/*    Beta float(8),*/
/*    ncomps int,*/
/*    UsedMarks float(8),*/
/*    ISAWG float(8),*/
/*    EISAWG float(8),*/
/*    ISAWG_run_time date format datetime22.3*/
/*);*/
/*quit;*/
/**/
/*proc metalib;*/
/* omr (library="ISPWarehouse_Research" );*/
/* update_rule=(delete);*/
/* select (*/
/*     ISAWG*/
/* );*/
/*run;*/
/*quit;*/


/* 
Section to transfer data produced with the old algorithm to a reference table
*/

/* 
First create the new table 
*/
proc sql;
create table db_write.ISAWG_OldData 
(
    SessionPartitionKey int,
    SessionID int,
    UCINumber char(20),
    CandidateNumber int,
    CentreNumber char(6),
    SessionAssessmentComponentID int,
    Alpha float(8),    
    Beta float(8),
    ncomps int,
    UsedMarks float(8),
    ISAWG float(8),
    EISAWG float(8),
    ISAWG_run_time date format datetime22.3
);
quit;

proc metalib;
 omr (library="ISPWarehouse_Research" );
 update_rule=(delete);
 select (
     ISAWG_OldData
 );
run;
quit;

/*
Then insert data into the new table
*/
    proc sql;
    insert into db_rs.ISAWG_OldData (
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
                                
        from db_rs.ISAWG;
quit;

/* 
Then delete the data from the ISAWG table 
*/
proc sql;
    delete * from db_rs.isawg;
quit;

/*
Add in the new columns
*/

/* code to add / drop columns from database tables and then to insert new data */
/* Get this for the schema of interest from SAS management console

(Plug-ins – Data library manager 
– then right-click on the ISPWarehouse_Research library
-select ‘Display LIBNAME Statement’. 

This has the password in its encrypted form, starting with {SAS002}.

*/

%let pw=;


/* Note that the table has to be referred to as the database sees it */
/* So use research rather than db_rs */

/* Add columns into the existing ISAWG table

*/

/*proc sql;*/
/*    connect to odbc*/
/*      (dsn='ISPWarehouse_SASAnalystAdmin' user='SASAnalystAdmin' PASSWORD="&pw");*/
/*      ;*/

/*    execute (*/
/*        alter table research.ISAWG*/
/*        add*/
/*            LinkSet int*/
/*    ) by odbc;*/

/*    disconnect from odbc;*/
/*quit;*/

/* Update metadata */
/*proc metalib;*/
/*omr (library="ISPWarehouse_Research");*/
/*update_rule=(delete);*/
/*select (ISAWG);*/
/*run;*/
/*quit;*/




/*
The columns are not in a nice order, maybe we should delete and then recreate the ISAWG table?
*/

proc sql;
    drop table db_write.ISAWG;
quit; 

proc metalib;
 omr (library="ISPWarehouse_Research" );
 update_rule=(delete);
 select (
     ISAWG
 );
run;
quit;

proc sql;
create table db_write.ISAWG 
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
    ISAWG_run_time date format datetime22.3
);
quit;

proc metalib;
 omr (library="ISPWarehouse_Research" );
 update_rule=(delete);
 select (
     ISAWG
 );
run;
quit;




