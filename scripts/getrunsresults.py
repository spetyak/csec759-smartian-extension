import sys
import os
import re
import json

RUN_DIRS = ["run1", "run2", "run3"]

def get_runs_results(run_dir_path):

    runs = os.listdir(run_dir_path)

    if (len(runs) < 3) or not set(RUN_DIRS).issubset(set(runs)):
        print(f"ERROR: There should be 3 run directories run1/, run2/, and run3/ in {run_dir_path}/\n" \
              "\tCheck that this is the correct directory and that runs were successful"
        )
        sys.exit(1)

    data = {}

    for run in RUN_DIRS:

        inner_path = run_dir_path + "/" + run + "/output/result-dfa-impact/dfa/"
        modes = os.listdir(inner_path)
        data[run] = {}

        for mode in modes:

            deeper_path = inner_path + mode + "/B6-smartian-1/"
            cases = os.listdir(deeper_path)
            data[run][mode] = {}

            for case in cases:

                deepest_path = deeper_path + case + "/"
                bug_dir = deepest_path + "bug/"
                data[run][mode][case] = {}

                if len(os.listdir(bug_dir)) > 0: # Case has identified bugs

                    log_path = deepest_path + "log.txt"

                    bug_find_times = []
                    trigger_sequences = []

                    with open(log_path, "r", encoding="utf-8") as file:
                        lines = file.readlines()

                    for i in range(len(lines)):

                        if "Fuzzing starts at" in lines[i]:
                            pattern = r"at (\w+:\w+:\w+)"
                            fuzzing_start_time = re.findall(pattern, lines[i])[0]
                            data[run][mode][case]["fuzzing start time"] = fuzzing_start_time

                        if "Time limit" in lines[i]:
                            pattern = r"Time limit : (\w+) s"
                            fuzzing_time_limit = re.findall(pattern, lines[i])[0]
                            data[run][mode][case]["fuzzing time limit"] = fuzzing_time_limit

                        if "found IntegerBug at a23" in lines[i]:
                            pattern = r"\[(.*)\] Tx"
                            bug_found_time = re.findall(pattern, lines[i])[0]
                            bug_find_times.append(bug_found_time) # add to the list of bug find times



                            sequence = []

                            for j in range(i+1, len(lines)):

                                # Get the transaction present in the bug triggering sequence
                                if "( => TX 0 <= )" in lines[j] or "(    TX " in lines[j]:
                                    pattern = r"(?<!\S)(\w+)(?=[(,])"
                                    transaction = re.findall(pattern, lines[j])[0]
                                    sequence.append(transaction)

                                if lines[j] == "\n":
                                    trigger_sequences.append(sequence) # add to the list of trigger sequences
                                    i = j + 1
                                    break

                    data[run][mode][case]["bug find times"] = bug_find_times
                    data[run][mode][case]["bug trigger sequences"] = trigger_sequences

    with open("runs_results.json", "w", encoding="utf-8") as output_file:
        json.dump(data, output_file, indent=4)

    return

                                        

def main():

    if len(sys.argv) != 2:
        print("Usage: python3 getrunsresults.py <a3_run_dir>")
        sys.exit(1)

    dir_path = os.getcwd() + "/" + sys.argv[1]
    if not os.path.isdir(dir_path):
        print("ERROR: Provided runs directory does not exist")
        sys.exit(1)

    get_runs_results(dir_path)

if __name__ == "__main__":
    main()
