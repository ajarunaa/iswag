
/*
macro variables:
@scoredat - Data set with all the scores 
            (grades, standardised scores, marks or whatever is being Kellied)
@assessid - Identifier for the assessment. Can be numeric (e.g. SessionAssessmentComponentID) 
            or a string (e.g. Assessment code).
            Note that everything with the same assessid will be treated as if it is the same
@personid - The person identifier (e.g. UciNumber)
@scorevar - The variable containing the scores we will work with
@outset -   Data set where output will be stored
*/

/* 
Tom Benton
April 2018
*/

%macro calculate_starting_parameters(scoredat, assessid, personid, scorevar, outset);

/*
RENAME SOME VARIABLES TO MATCH ORIGINAL SQA CODE
*/
data tempinitial; 
    set &scoredat;
    keep &personid &assessid &scorevar;
    rename &scorevar = num_grade;
run;

proc sort data = tempinitial; by &personid; run;

/*
Count maximum number of entries by any candidate
*/
proc freq noprint data = tempinitial noprint;
    table &personid/out = tempentsperperson;
run;

proc sql noprint;
    select max(count) into :maxents trimmed
    from tempentsperperson;
quit;

%put The maximum number of entries by any single person was &maxents;

/*
TOM BRAMLEY CODE BELOW (MOSTLY UNTOUCHED BY ME)
*/

proc freq noprint data = tempinitial;
  table &assessid / out = work.tempsubs (drop = count percent) noprint;
run; /* table of subjects this year */

data _null_;
  set work.tempsubs nobs = n;
  call symput('nsubs', left(put(n, 5.)));
  stop;
run;  /* nsubs = number of subjects */


data work.tempstats (keep = &assessid pres comp)
     work.aandd (keep = val) ;

   array s{&nsubs} $ _temporary_ ;               /* subject codes  */

   array npres{&nsubs} _temporary_ ;           /* presentations  */
   array ncomp{&nsubs} _temporary_ ;           /* comparisons  */

   array nd{&nsubs} _temporary_ ;              /* D vector       */
   array na{&nsubs, &nsubs} _temporary_ ;      /* A matrix       */

   array res{&maxents} _temporary_  ;           /* results for one candidate */
   array ls{&maxents} _temporary_  ;            /* index of subjects for cand */

   retain nsubs total nnc;


   if _n_ = 1 then do i = 1 to &nsubs; /* initialise arrays */
         set work.tempsubs;
         s{i} = &assessid;
         nd{i} = 0;
         npres{i} = 0;
         ncomp{i} = 0;
         do j = 1 to &nsubs;
            if i = j then na{i, j} = 1;
            else na{i, j} = 0;
         end;
   end;

  set tempinitial end = last;
  by &personid;

  if first.&personid then do;  /* initialise candidate variables */
     nsubs = 0;
     total = 0;
     do i = 1 to dim(ls);
        ls{i} = .;
        res{i} = .;
     end;
  end;

  nsubs = nsubs + 1;
  total = total + Num_Grade;
  do i = 1 to &nsubs;   /* increment cand and global vars */
     if s{i} = &assessid then do;
        ls{nsubs} = i;
        res{nsubs} = Num_Grade;
        npres{i} = npres{i} + 1;
     end;
  end;

  if last.&personid and nsubs >= 2 then do;  /* if this cand took 2+ subjects */
     do i = 1 to nsubs;
        ncomp{ls{i}} = ncomp{ls{i}} + 1;
        nd{ls{i}} = nd{ls{i}} + (total - nsubs*res{i}) / (nsubs - 1);
     end;
     do i = 1 to nsubs - 1;
        do j = i + 1 to nsubs;
           na{ls{i}, ls{j}} = na{ls{i}, ls{j}} -1 /(nsubs - 1);
           na{ls{j}, ls{i}} = na{ls{j}, ls{i}} -1 /(nsubs - 1);
        end;
     end;
  end;

  if last then do;/* end of input file     */

    nnc = 0;
    do i = 1 to &nsubs;  /* total comparisons      */
       nnc = nnc + ncomp{i};
    end;

    do i = 1 to &nsubs; /* output presentations and comparisons */
       &assessid = s{i};
       pres = npres{i};
       comp = ncomp{i};
       output work.tempstats;
    end;

    val = 9999999;
    output work.aandd;
    val = &nsubs;
    output work.aandd;
    do i = 1 to &nsubs; /*  output A matrix */
       do j = 1 to &nsubs;
          if ncomp{i} > 0 and ncomp{j} > 0 then do;
             if i = j then na{i, i} = ncomp{i} * (1 + ncomp{i} / nnc);
             else na{i, j} = na{i, j} + (ncomp{i} * ncomp{j}) / nnc;
          end;
          val = na{i, j};
          output work.aandd;
       end;
    end;

    do i = 1 to &nsubs; /*  output D vector */
       val = nd{i};
       output work.aandd;
    end;

  end;


  run;

  /*
  Now the proc iml which solves the linear equations 
  */

  proc iml;
    reset log;
    create work.temprats var {nr};
    use work.aandd;
    start singtest;  /* if A singular then use generalised inverse */
       onerror = "if singular then do; singular=0; nr=ginv(a)*d;
                print '***** Using GINV to recover from previous error *****';
                call push(onerror); resume; end;";
       call push(onerror);
       singular = 1;
       nr = solve(a, d);
       singular = 0;
   finish;

 read next into type;
 read next into rank;
 /* type='N';
 rank=&nsubs;      */
 r2 = rank ** 2;
 cr2 = char(r2);
 cr = char(rank);
 call symput('p2', cr2);
 call symput('p', cr);
 read next &p2 into a;
 read next &p into d;
 a = shape(a, rank, rank);
 d = shape(d, rank, 1);
 call singtest;
 if nrow(nr) = 0 then nr = {[&p2] .};
 nr = shape(nr, rank, 1);
 append from nr;
 free type rank r2 cr2 cr a d nr;

 quit;

/*
 Merge the tempstats and temprats datasets  
 */

data &outset;
  merge tempstats temprats;
run;

proc datasets nolist;
    delete tempinitial tempentsperperson tempsubs aandd temprats tempstats;
quit;

%mend calculate_starting_parameters;
