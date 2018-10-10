---
title: "Instant summary of achievement without grades (ISAWG)"
subtitle: "Draft notes for developers"
output: html_document
---



## Background

The Instant Summary of Achievement (ISAWG) measure is a measure which, summarises a candidates achievement in all the exams they have taken with either OCR or CIE within a given session.

ISAWG uses Principal Components Analysis (PCA) calculated using the 'alternating regression' approach to provide an estimate of the overall ability of each candidate. It is based upon candidates raw scores and as such has the potential to be used in awarding.

It is possible for candidates to have multiple ISAWG values. This happens if they are one of the rare candidates that take some of the components from one link set and some of the components from another. Each SessionAssessmentComponentID should only occur in one link set.



## Structure of the scheduled job

`ISAWG_master_program.sas` runs the whole job. This program sets libnames and paths, gets the sessions to process and runs the `%process_sessions` macro.

The `%process_sessions` macro iterates over all required sessions. For each session, the macro gets the unscaled marks by candidate for each component in the session. Then the `%find_linked_sets` macro looks for common candidates between assessment components. This works by finding all directly linked components, then adding all (remaining) components linked to those already linked, 
...and so on until convergence. The output is a table of SessionAssessmentComponentIDs with a LinkSet number.

Only SessionAssessmentComponentIDs with at least 20 candidates (this value is configurable in the setup dataset) and linked sets containing more than one component are kept in the analysis. The marks dataset is subset for these components. The mean and standard deviation of marks by component in calculated. Components with a standard deviation of zero are removed. Standardised marks (Unscaled marks) are calculated by taking away the mean from the unscaled marks and then dividing by the standard deviation. These are held in the marks2 dataset and this has one link set per SessionAssessmentComponentID.

Then the ISAWG data variables are initialised and then the `%process_linked_sets` macro runs. The first step in this macro is to subset the marks dataset for the components in the link set. Then the `%calculate_starting_parameters` macro runs. The `%calculate_starting_parameters` macro uses the Kelly method to calculate the starting parameters. This outputs a table called KellyRes which has pres comp and NR for each SessionAssessmentComponentID in the link set. These are then fed into the dataset startpars, which is then used in the `%calculate_isawg` macro.

The `%calculate_isawg` macro uses the subset dataset marks3 to process.  Using the standardised marks (Unscaled marks, confusingly) two regressions are run. The first regression is for each pupil; the abilities (ISAWG) are set equal to the regression coefficients. The second regression is for each SessionAssessmentComponentID; the loadings are set equal to the regression coefficients. This macro outputs two datasets. The first pupisawgs, gives an ISAWG for each UCINumber. It also has the number of components it is based on. The second dataset, compswithisawg has for each record in the marks3 dataset (i.e. for each candidate in each component), the candidates' ISAWG (this is the same across components and their EISAWG (The external ISAWG - their ISAWG calculated without the component of interest). 

All the linked sets are processed, the data set together and written to the Research.ISAWG table. Then any further sessions are processed. 

