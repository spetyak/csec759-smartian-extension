import sys
import os
import json

def json_to_table(filepath):

    data = None
    table = [[["" for i in range(4)] for j in range(2)] for k in range(3)]

    with open(filepath, "r", encoding="utf-8") as file:
        data = json.load(file)

    for i, run_key in enumerate(data.keys()): # Run

        for j, mode_key in enumerate(data[run_key].keys()): # Mode

            for k, case_key in enumerate(data[run_key][mode_key].keys()): # Case

                if len(data[run_key][mode_key][case_key].keys()) > 0:
                    table[i][j][k] = "       FOUND       "
                else:
                    table[i][j][k] = "       MISSED      "

    return table

def print_results(res_tabl):

    print(
"=====================================================================================================\n" \
"=                                            PREDICTIONS                                            =\n" \
"=====================================================================================================\n" \
"|                   |                   |                   |    Intermediate   |                   |\n" \
"|                   |      Original     |      Control      |      Control      |       Variant     |\n" \
"|                   |      (Primary)    |    (Regression)   |  (Addt. Variant)  |      (Variant)    |\n" \
"|-------------------|-------------------|-------------------|-------------------|-------------------|\n" \
"| NO EXTENDED   Run1|       MISSED      |       FOUND       |       MISSED      |       MISSED      |\n" \
"| FUZZING       Run2|       MISSED      |       FOUND       |       MISSED      |       MISSED      |\n" \
"| (Ablation)    Run3|       MISSED      |       FOUND       |       MISSED      |       MISSED      |\n" \
"|-------------------|-------------------|-------------------|-------------------|-------------------|\n" \
"| EXTENDED      Run1|       MISSED      |       FOUND       |       FOUND       |       MISSED      |\n" \
"| FUZZING       Run2|       MISSED      |       FOUND       |       FOUND       |       MISSED      |\n" \
"|               Run3|       MISSED      |       FOUND       |       FOUND       |       MISSED      |\n" \
"=====================================================================================================\n"
    )

    print(
f"=====================================================================================================\n" \
f"=                                            RUN RESULTS                                            =\n" \
f"=====================================================================================================\n" \
f"|                   |                   |                   |    Intermediate   |                   |\n" \
f"|                   |      Original     |      Control      |      Control      |       Variant     |\n" \
f"|                   |      (Primary)    |    (Regression)   |  (Addt. Variant)  |      (Variant)    |\n" \
f"|-------------------|-------------------|-------------------|-------------------|-------------------|\n" \
f"| NO EXTENDED   Run1|{res_tabl[0][1][1]}|{res_tabl[0][1][3]}|{res_tabl[0][1][2]}|{res_tabl[0][1][0]}|\n" \
f"| FUZZING       Run2|{res_tabl[1][1][1]}|{res_tabl[1][1][3]}|{res_tabl[1][1][2]}|{res_tabl[1][1][0]}|\n" \
f"| (Ablation)    Run3|{res_tabl[2][1][1]}|{res_tabl[2][1][3]}|{res_tabl[2][1][2]}|{res_tabl[2][1][0]}|\n" \
f"|-------------------|-------------------|-------------------|-------------------|-------------------|\n" \
f"| EXTENDED      Run1|{res_tabl[0][0][1]}|{res_tabl[0][0][3]}|{res_tabl[0][0][2]}|{res_tabl[0][0][0]}|\n" \
f"| FUZZING       Run2|{res_tabl[1][0][1]}|{res_tabl[1][0][3]}|{res_tabl[1][0][2]}|{res_tabl[1][0][0]}|\n" \
f"|               Run3|{res_tabl[2][0][1]}|{res_tabl[2][0][3]}|{res_tabl[2][0][2]}|{res_tabl[2][0][0]}|\n" \
f"=====================================================================================================\n"
    )

    return



def main():

    if len(sys.argv) < 2:
        print("Usage: python3 resultstotable.py <runs_results.json>")
        sys.exit(1)

    filepath = os.getcwd() + "/" + sys.argv[1]
    if not os.path.exists(filepath):
        print("ERROR: Provided json file does not exist")
        sys.exit(1)
    throwaway, input_file_ext = os.path.splitext(sys.argv[1])
    if input_file_ext != ".json":
        print("ERROR: Provided file is not a json file")
        sys.exit(1)

    result_table = json_to_table(filepath)
    print_results(result_table)

if __name__ == "__main__":
    main()
