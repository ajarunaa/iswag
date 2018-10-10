
/* 
Tom Benton
April 2018 
*/
%macro process_linked_sets;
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

        %calculate_isawg(marks3, pupisawgs, saccoefs, CompsWithISAWG);

        /* Create the ISAWG dataset for the current link set. 
        These will be set together to create the overall ISAWG table */
        data allisawgs_&SessionID._&currlink.;
            set allisawgs CompsWithISAWG (in = b);

            if b then
                linkset = &currlink;
        run;

      
        proc datasets nolist;   
            delete kellyres startpars compswithisawg pupisawgs links: marks3;
        quit;

    %end;
%mend process_linked_sets;