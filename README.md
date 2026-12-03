<!-- Setup, smoke-test and reproduction commands, expected outputs, runtime estimate, and known limitations. -->

# SMARTIAN Reproduction

This README is meant to help reproduce the environment used to recreate and extend the experiment performed in the research paper SMARTIAN: Enhancing Smart Contract Fuzzing with Static and Dynamic Data-Flow Analyses. 

While the GitHub repository does include the SMARTIAN tool as a subdirectory, I recommend that if you actually wish to run the artifact/tool that you clone the repositories from the GitHubs linked below and apply the patches available in the patches/ directory.



## Setup

Clone the Smartian-Artifact base repository from https://github.com/SoftSec-KAIST/Smartian-Artifact grabbing the most recent commit (Commit 3860857):
```
git clone https://github.com/SoftSec-KAIST/Smartian-Artifact.git
```

In order to recreate the environment used for this reproduction Ubuntu 20.04 VM image must be used with Docker version 20.10.3 installed on a machine with at least 16 GB of RAM and 8 cores. This particular experiment was performed as an instance on the stack.ritsec.cloud Openstack to allow for 24/7 remote computing.

Ideally Docker 20.10.3 is installed. However, in my haste of trying to get a working build it appears I just installed the most recent compatible release for Ubuntu 20.04. The instructions to do that are as follows:
```
sudo apt udpate
sudo apt install docker.io
sudo systemctl start docker
sudo systemctl enable docker
```

The correct Docker version 20.10.3 can be installed using the following commands:
```
# 20.10.3 installation instructions produced by Claude (Sonnet 5)

# Update package index and install prerequisites
sudo apt-get update
sudo apt-get install -y \
    ca-certificates \
    curl \
    gnupg \
    lsb-release

# Add Docker's official GPG key
sudo mkdir -p /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg

# Set up the docker repository
echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
  $(lsb_release -cs) stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null


# Update package index again
sudo apt-get update

# Find the exact package version string for 20.10.3
apt-cache madison docker-ce | grep 20.10.3

# Install that specific package version (replacing VERSION_STRING with the string from the previous step)
sudo apt-get install -y docker-ce=<VERSION_STRING> docker-ce-cli=<VERSION_STRING> containerd.io
```

Ensure Docker was installed successfully
```
sudo docker --version
sudo docker run hello-world
```

Additionally, Docker should be able to be run without typing sudo by adding the current user to a sudo group:
```
sudo groupadd docker
sudo usermod -aG docker $USER
newgrp docker
```

Ensure the permission change is reflected:
```
docker run hello-world
```



## Reproduction Commands

Using an Ubuntu 20.04 VM with at least 16 GB of storage and Docker 20.10.3 installed, copy the SmartianArtifactChanges.patch file from the environment/ directory of this zip to the base directory of the Smartian-Artifact repo. Once copied there, apply changes to be up to speed with my experiments using:
```
git apply --check SmartianArtifactChanges.patch
git apply SmartianArtifactChanges.patch
```

This will apply the changes made to the Smartian-Artifact repository that were used as part of this evaluation effort. This should include all alterations to experiment scripts and Docker image generation, as well as the inclusion of the B4 benchmark files and directory used to run the control and variant experiments.

Additionally, changes were made to the actual Smartian tool logic from the base Smartian repo. Those changes can be applied in the base directory of a clone of that repo at commit badd4ff.
```
git apply --check SmartianToolChanges.patch
git apply SmartianToolChanges.patch
```


Once completed, confirm B1 and B8 contracts are in the benchmarks/ directory:
```
ls benchmarks/
```

Then, create the SMARTIAN Docker image and environment by running:
```
./build.sh
```


Because the Artifact scripts are already altered to link the spawned Docker containers to the local repo they should run fine after the patches are applied to both the Artifact and Tool. If they for some reason fail, spin up a throwaway Docker container linked to the local tool repo to compile the Smartian code and save it locally. This will then be what the Artifact scripts use to pull the extended code for testing.
```
docker run --rm -v /home/smartian-user/Smartian:/home/test/tools/Smartian -it smartian-artifact
$ cd tools/Smartian/
$ make
$ exit
```


Now that the SMARTIAN Docker environment is ready to go, from the base directory of the artifact repo launch the pilot run script using:
```
./test.sh
```

This will generate an output directory named "final_test_" followed by the system date/time at launch.

No output will be actively printed to the console as it is being redirected to the stdout.log file in the run directory. It is recommended to switch to another terminal window during execution to ensure the directory was created successfully. 

Upon completion the script will echo an exit status of 0 and supply the name of the run output directory.

The test.sh script calls test_dfa_impact.sh to perform the testing. Currently test_dfa_impact.sh is configured to run on the B1 benchmark (the larger regression test). To run on the depth-dependent contracts change all occurences of "B1" in the code of the test_dfa_impact.sh script to "B8" and then execute ./test.sh after saving the changes. 



## Excpected Outputs

The test.sh script will create a final_test_* directory containing the following files and dirtectories:

    final_test_*
    ├── runs_meta.json                              # Start/end time of full pilot run test
    └── run1/
        ├── output/                                         # Raw run output
        │   └── result-dfa-impact/                          # test_dfa_impact.sh output
        │       └── dfa/                                    # Contracts run in DFA mode
        │           ├── extended-fuzzing/                   # Cases run with extended fuzzing
        │           │   └── B1-smartian-1/
        │           │       ...
        │           │       └── 2018-XXXXX/         # Log/coverage/bug info for a contract
        │           └── no-extended-fuzzing 
        │               └── ...
        ├── stdout.log                              # Log of stdout from test_dfa_impact.sh
        ├── stderr.log                              # Log of stderr from test_dfa_impact.sh
        ├── meta.json                               # Run start/end times and exit status
        └── resource_usage.log                      # General run resource usage info



## B1 Benchmark Result Plot

With the output from the test.sh script on the B1 benchmark it is possible to run the plotting script provided in the SMARTIAN artifact to get a simplified view of which contracts were found and which were missed. This is because the B1 benchmarks has recorded binary points at which the integer bugs occur so they can be checked for by the plotting script. To do so simply run:

```
python scripts/plot_b1_cve.py final_test_<date+time>/run1/output/result-dfa-impact/dfa/extended-fuzzing/B1-smartian-1/

python scripts/plot_b1_cve.py final_test_<date+time>/run1/output/result-dfa-impact/dfa/no-extended-fuzzing/B1-smartian-1/
```


## Runtime Estimate

The test.sh script takes about 58 hours to complete both the baseline and extended fuzzing modes for the B1 benchmark's 58 contracts. For the B8 benchmark (the depth-focused contracts) execution for both modes takes about 10 hours.



## Known Limitations



## Authors

Sean Petyak 
sp9705@rit.edu