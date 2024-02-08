
/* Create ISAWG_coversheet table on ISP Warehouse Research */

libname db_write meta metaout=data library="ISPWarehouse_Research"; 

proc sql;
create table db_write.ISAWG_coversheet 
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
     ISAWG_coversheet
 );
run;
quit;


