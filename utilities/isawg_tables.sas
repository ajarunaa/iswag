
/* Create ISAWG table on ISP Warehouse Research */

libname db_write meta metaout=data library="ISPWarehouse_Research"; 
libname db_adhoc meta metaout=data library="ISPWarehouse_Adhoc"; 
libname db_rs meta library = "ISPWarehouse_Research";
libname db_ad meta library = "ISPWarehouse_Adhoc";
libname db_ca meta library = "ISPWarehouse_CandidateAssessment";


/* To first create the ISAWG table */

proc sql;
create table db_write.ISAWG 
(
    SessionPartitionKey int,
    SessionID int,
    UCINumber char(20),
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
     ISAWG
 );
run;


/* code to add / drop columns from database tables and then to insert new data */
/* Get this for the schema of interest from SAS management console

(Plug-ins – Data library manager 
– then right-click on the ISPWarehouse_Research library
-select ‘Display LIBNAME Statement’. 

This has the password in its encrypted form, starting with {SAS002}.

*/

%let pw= ;


/* Note that the table has to be referred to as the database sees it */
/* So use research rather than db_rs */

/* to add table use 

execute (
    alter table adhoc.ISAWG_temp
    add
        businessstreamid char(2)
) by odbc;

*/

proc sql;
 connect to odbc
  (dsn='ISPWarehouse_SASAnalystAdmin' user='SASAnalystAdmin' PASSWORD="&pw");
  ;

execute (
    alter table adhoc.ISAWG_temp
    add
        LinkSet int
/*,
        CandidateNumber int,
        CentreNumber char(6)*/
) by odbc;


disconnect from odbc;
quit;

/************************************************************************************/

/* Section to add columns for CandidateNumber and CentreNumber to the table
and then populate these columns */

/* First write a copy of the table to adhoc */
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
    UsedMarks float(8),
    ISAWG float(8),
    EISAWG float(8),
    ISAWG_run_time date format datetime22.3
);
quit;

proc metalib;
 omr (library="ISPWarehouse_Adhoc" );
 update_rule=(delete);
 select (
     ISAWG_temp
 );
run;


    proc sql;
    insert into db_adhoc.ISAWG_temp (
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
        from db_rs.ISAWG;
quit;

/* Then insert the new columns into the tables */

proc sql;
 connect to odbc
  (dsn='ISPWarehouse_SASAnalystAdmin' user='SASAnalystAdmin' PASSWORD="&pw");
  ;

execute (
    alter table research.ISAWG
    add
        CandidateNumber int,
        CentreNumber char(6)
) by odbc;


disconnect from odbc;
quit;

/*proc sql;*/
/* connect to odbc*/
/*  (dsn='ISPWarehouse_SASAnalystAdmin' user='SASAnalystAdmin' PASSWORD="&pw");*/
/*  ;*/
/**/
/*execute (*/
/*    alter table research.ISAWG*/
/*    drop column*/
/*        businessstreamid*/
/*) by odbc;*/
/**/
/**/
/*disconnect from odbc;*/
/*quit;*/

/* Update metadata */
proc metalib;
omr (library="ISPWarehouse_Adhoc");
update_rule=(delete);
select (isawg_temp);
run;


/* Now for each session append the new data and write to the database */

%let sessionID = 3153;
%let spk = 1601;

/* Now get candidate details */
PROC SQL;
   CREATE TABLE WORK.isawg&sessionID AS 
   SELECT DISTINCT t2.SessionPartitionKey, 
          t2.SessionID, 
          t2.UCINumber, 
          t2.SessionAssessmentComponentID, 
          t1.CandidateNumber, 
          t1.CentreNumber, 
          t2.Alpha, 
          t2.Beta, 
          t2.ncomps, 
          t2.UsedMarks, 
          t2.ISAWG, 
          t2.EISAWG, 
          t2.ISAWG_run_time
      FROM db_CA.CandidateComponentResults t1, db_ad.ISAWG_TEMP t2
      WHERE (t1.SessionPartitionKey = t2.SessionPartitionKey 
        AND t1.SessionAssessmentComponentID = t2.SessionAssessmentComponentID 
        AND t1.UciNumber = t2.UCINumber) 
        AND (t1.IsDeletedFromSource NOT = 1 
        AND t1.AbsentInd IS MISSING 
        AND t1.SessionPartitionKey = &spk AND t2.SessionID = &sessionID);
QUIT;




/*insert data saved in work*/
proc sql;
delete * from db_rs.isawg 
where sessionid = &sessionid;
quit;

/* need to match the order of the columns in the table that youre updating from to
the order of the columns in the able you're updating */
   proc sql;
    insert into db_rs.ISAWG (SessionPartitionKey,
                SessionID,
                UCINumber, 
                SessionAssessmentComponentID,
                alpha,
                beta,
                isawg,
                ncomps,
                eisawg,
                isawg_run_time,
                UsedMarks)
        select 
                SessionPartitionKey,
                SessionID,
                UCINumber, 
                SessionAssessmentComponentID,
                alpha,
                beta,
                isawg,
                ncomps,
                eisawg,
                isawg_run_time,
                UsedMarks
        from work.Isawg&sessionID
    ;
quit;
