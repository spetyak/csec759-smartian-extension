#!/bin/bash

SCRIPTDIR=$(dirname $0)
OUTDIR=$(realpath $SCRIPTDIR/../output)

if [ "$#" -ne 1 ]; then
    echo "Usage: $0 <iterN>"
    exit
fi

if ls $OUTDIR/B1-smartian-* 1> /dev/null 2>&1; then
    echo "$OUTDIR/B8_subset-smartian-* exists, please remove it."
    exit 1
fi

if ls $OUTDIR/result-dfa-impact 1> /dev/null 2>&1; then
    echo "$OUTDIR/result-dfa-impact exists, please remove it."
    exit 1
fi

mkdir -p $OUTDIR/result-dfa-impact

# CHANGED B1 to B1_subset to use 2 randomly chosen contracts
# ADDED FAILED CONTRACT (2018-13722) VARIATIONS TO TEST SMARTIAN FUZZING

# With both data-flow analyses enabled.
# for i in $(seq $1); do
#     python $SCRIPTDIR/run_experiment.py B1_subset smartian 3600
# done
# mkdir -p $OUTDIR/result-dfa-impact/dfa
# mv $OUTDIR/B1_subset-smartian-* $OUTDIR/result-dfa-impact/dfa/

for i in $(seq $1); do
    python $SCRIPTDIR/run_experiment.py B1 smartian 3600
done
mkdir -p $OUTDIR/result-dfa-impact/dfa/no-extended-fuzzing
mv $OUTDIR/B1-smartian-* $OUTDIR/result-dfa-impact/dfa/no-extended-fuzzing/

for i in $(seq $1); do
    python $SCRIPTDIR/run_experiment.py B1 smartian 3600 --useextendedfuzzing
done
mkdir -p $OUTDIR/result-dfa-impact/dfa/extended-fuzzing
mv $OUTDIR/B1-smartian-* $OUTDIR/result-dfa-impact/dfa/extended-fuzzing/



# With only static data-flow analysis enabled.
# for i in $(seq $1); do
#     python $SCRIPTDIR/run_experiment.py B1_subset smartian 3600 --noddfa
# done
# mkdir -p $OUTDIR/result-dfa-impact/static
# mv $OUTDIR/B1_subset-smartian-* $OUTDIR/result-dfa-impact/static/

# With only dynamic data-flow analysis enabled.
# for i in $(seq $1); do
#     python $SCRIPTDIR/run_experiment.py B1_subset smartian 3600 --nosdfa
# done
# mkdir -p $OUTDIR/result-dfa-impact/dynamic
# mv $OUTDIR/B1_subset-smartian-* $OUTDIR/result-dfa-impact/dynamic/

# Without any data-flow analysis.
# for i in $(seq $1); do
#     python $SCRIPTDIR/run_experiment.py B1_subset smartian 3600 "--noddfa --nosdfa"
# done
# mkdir -p $OUTDIR/result-dfa-impact/nodfa
# mv $OUTDIR/B1_subset-smartian-* $OUTDIR/result-dfa-impact/nodfa/
