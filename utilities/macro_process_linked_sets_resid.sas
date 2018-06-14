
/* 
Tom Benton
April 2018
*/
%macro process_linked_sets_resid;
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

        %calc_isawg_with_resid(marks3, pupisawgs, saccoefs, CompsWithIsawg);

        data allisawgs_&SessionID;
            set allisawgs CompsWithISAWG (in = b);

            if b then
                linkset = &currlink;
        run;

        /* 
        Write dataset to Y drive
        */

        libname out "\\filestorage\AsmntDir\RD\Internal\Active Projects\2017-18\RP17-18_D3_Application_of_ISAWG_to_Marker_Monitoring\data";

        proc sql;
            delete from out.ISAWG_&SessionID
                where sessionID = &SessionID 
                    and SessionPartitionKey = &spk
                    and linkset = &currlink;
        quit;

 
        proc sql;
           insert into out.ISAWG_&SessionID (
                SessionPartitionKey,
                SessionID,
                UCINumber, 
                CentreNumber,               
                CandidateNumber,
                SessionAssessmentComponentID,
                LinkSet,
                UsedMarks,
                alpha,
                beta,
                isawg,
                ncomps,
                eisawg,
                resid2,
                isawg_run_time)
            select 
                SessionPartitionKey,
                SessionID,
                UCINumber, 
                CentreNumber,
                CandidateNumber,
                SessionAssessmentComponentID,
                LinkSet,               
                UsedMarks,
                alpha,
                beta,
                isawg,
                ncomps,
                eisawg,
                resid2,
                isawg_run_time
            from work.allisawgs_&SessionID
            ;
        quit;


    %end;


%mend process_linked_sets_resid;