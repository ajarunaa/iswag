InstantSummaryOfAchievement
===========================

Maintainer: Nicole Klir <Klir.N@cambridgeassessment.org.uk>

# About

The Instant Summary of Achievement (ISAWG) measure is a single
measure, summarising a candidates achievement in all the exams they
have taken with either OCR or CIE within a given session.

ISAWG uses Principal Components Analysis (PCA) calculated using the
'alternating regression' approach to provide an estimate of the
overall ability of each candidate. It is based upon candidates raw
scores and as such has the potential to be used in awarding.

Further information is available in Tom Benton's 2015 research project
report (Y:\RD\Internal\Final
Reports\2015\TCB_5.10_GradeFreeSummariesOfAchievementv2.pdf)

# Input

- Run the Setup script in the sas-scheduling project. [sas-scheduling](https://git.cambridgeassessment.org.uk/ard/sas-scheduling)
- The ISAWG is an overnight scheduled job.
- The ISAWG is based on the available marks for a particular candidate
  and as such updates every time new marks are received.

# Setup

Run the Setup script in the sas-scheduling project, setup folder 
(SAS_Master_setup.py in the [sas-scheduling](https://git.cambridgeassessment.org.uk/ard/sas-scheduling)) to populate the data in the IncludedSessions.txt table and save to a specified service folder (prod, dev, uat).
ISAWG scores will only be calculated for sessions listed in
this table.

Edit the following setup files located in the setup folder in the sas-scheduling project:
- Add new sessions to the input_set_up_text.txt file (required input parameters: Service_name,	SessionID, StartDate,	EndDate, BusinessStreamID,	Business_Stream,	SessionPartitionKey).

- Modify extra parameters (CommonCandidates, ConvergenceCriterion, Iteration) for specific session in a config_extra_overwritten.txt file
The default parameters are listed in config_extra_default.txt. 


# Output

Creates a table `ISAWG` in `ISPWarehouse_Research` with the following columns:

- *LinkSet* The set used to calculate the ISAWG
- *ISAWG* Candidates score calculated from all components
- *EISAWG* Candidates score calculated from all components except the
  one of interest
- *Alpha* PCA coefficient for the component
- *Beta* PCA coefficient for the component
- *ncomps* Number of components included in the ISAWG calculation
- *UsedMarks* Marks used in the calculation (Note: these are
  standardised within the analysis by transforming the marks on each
  assessment to have a mean of zero and a standard deviation of one
  amongst the candidates that took the assessment)



# Contents

- `code` contains the a series of SAS files. These contain the code for the ISAWG master program and the macros required by the deployed SAS service.
- `utilities` contains miscellaneous scripts related to ISAWG.  Includes some
  tests to ensure that ISAWG is being calculated correctly and a macro
  to calculate a custom externalised ISAWG.
- The main folder contains CHANGELOG and README files, as well as a Python script which can be used to deploy the service to either of the DEV, UAT or PRD servers.

### Temporary change to test GitLab to GitHub migration.
Adding a test image to verify that attachments are migrated and rendered correctly after the migration to GitHub.
![SAS Master Flow](SAS_Master_flow.png)