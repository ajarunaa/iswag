'''Install ISAWG
13 April 2018

Nicole Klir

This script will install the macro scripts required for the
ISAWG service to a specified environment.  If you wish
to install the service on the production server, you must have
permission from SAS Management first.

Written in Python 2

Adapted from code written by James Keirstead for the Malpractice Screening service
'''

import sys
import os
import shutil
import getpass, socket
import time
import subprocess
import glob

def challenge_user():
    print("You must have permission from SAS Management to install this service on PRD.")
    resp = raw_input("Do you have permission? (y/n) ")
    return resp

def get_path(env):
    return {
        'dev': '//sdsasap002/SASDATA_DEV/',
        'uat': '//srsasap701/sasdata/',
        'prd': '//spsasap003/SASDATA_prd/'
        }[env]

def install(env, resp):
    print("Installing to " + env + "...")

    # Set up the target path (macro and master code are saved in 2 different locations)
    path = get_path(env)
    target_dir = os.path.join(path, "CA_ScheduledJobs", "ARD_InstantSummaryofAchievement", "code")
    target_dir_master = os.path.join(path, "CA_ScheduledJobs", "ARD_InstantSummaryofAchievement")

    # Remove the old directory for a clean install
    if os.path.exists(target_dir):
        shutil.rmtree(target_dir)
		
    # Remove the old master script at the root for a clean install		
    if os.path.exists(os.path.join(target_dir_master,"ISAWG_master_program.sas")):
        os.remove(os.path.join(target_dir_master,"ISAWG_master_program.sas"))
		
    # Copy the files
    os.makedirs(target_dir)
    files = glob.iglob(os.path.join("code", "macro_*.sas"))
    for file in files:
        if os.path.isfile(file):
            shutil.copy(file, target_dir)
			
    if os.path.isfile(os.path.join("code", "ISAWG_master_program.sas")):
        shutil.copy(os.path.join("code", "ISAWG_master_program.sas"), target_dir_master)
			
    # Create file containing promoter details
    version = subprocess.check_output(["git", "describe", "--always"], universal_newlines = True).strip()
    promotion = """Installation summary
===========================
version:                 %s
installed by:            %s
from computer:           %s
on:                      %s
SAS Management ok?       %s
    """ % (version,
           getpass.getuser(),
           socket.gethostname(),
           time.strftime("%Y-%m-%d %H:%M:%S", time.localtime()),
           resp.upper())
    file = open(os.path.join(target_dir, "install.log"), 'w')
    file.write(promotion)
    file.close()		



if __name__ == "__main__":

    # Open standard output in unbuffered mode
    #sys.stdout = os.fdopen(sys.stdout.fileno(), 'w', 0)

    # Verify the arguments
    args = sys.argv

    if len(args) != 2 or args[1] not in ['dev', 'uat', 'prd']:
        print("You must specify the server environment that you wish to install the service.")
        print("The choices are 'dev', 'uat', or 'prd'.\n")

    # If prd, challenge the user
    env = args[1]
    if env == "prd":
        response = challenge_user()
        if response.upper() != "Y":
            sys.exit("Please contact Management.S@cambridgeassessment.org.uk to seek installation permission.")

    else:
        response = "NA"

    install(env, response)
    
    print("complete.")
