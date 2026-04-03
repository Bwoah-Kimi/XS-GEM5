#! /bin/bash

set -x

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
gem5_home="$(cd "${SCRIPT_DIR}/../.." && pwd)"  # The root of GEM5 project
zebra_root="$(cd "${gem5_home}/.." && pwd)"
llm_dse_root="$(cd "${zebra_root}/.." && pwd)"
export gem5=$gem5_home/build/RISCV/gem5.opt # GEM5 executable
export gcpt_restorer="${llm_dse_root}/simulation/NEMU/resource/gcpt_restore/build/gcpt.bin"
export dramsim3_ini="${llm_dse_root}/simulation/GEM5/xiangshan_DDR4_8Gb_x8_2400.ini"

export log_file="log.txt"
export output_dir=${gem5_home}/output
mkdir -p $output_dir

export benchmark="gcc_166"


check() {
    if [ $1 -ne 0 ]; then
        echo FAIL
        touch abort
        exit
    fi
}
export -f check


function run() {
    set -x
    cpt=$1
    warmup_len=${2:-20000000}
    total_len=${3:-40000000}
    if [[ -n "$4" ]]; then
        work_dir=$4
    else
        work_dir=$PWD
    fi

    # used for touch completed or abort in $work_dir
    cd $work_dir

    # cpt_option related
    cpt_name=$(basename -- "$cpt")
    extension="${cpt_name##*.}"
    cpt_option="--generic-rv-cpt=$cpt --gcpt-restorer=${gcpt_restorer}"
    if [[ $extension != "gz" && $extension != "zstd" && $extension != "raw" ]]; then
        cpt_option="--generic-rv-cpt=$cpt --raw-cpt"
    fi

    # used for count interval cycles
    interval_size=20000000
    interval_cycle_file=${work_dir}/interval_cycle.txt
    interval_cycle_args="--enable-interval-cycle --interval-size=${interval_size} --interval-cycle-file=${interval_cycle_file}"


        # --l1i_size=64kB --l1i_assoc=8 \
        # --l1d_size=64kB --l1d_assoc=8 \

    $gem5 $gem5_home/configs/example/fs.py \
        --xiangshan-system --cpu-type=DerivO3CPU \
        --mem-size=8GB \
        --caches --cacheline_size=64 \
        --l1i_size=8kB --l1i_assoc=8 \
        --l1d_size=64kB --l1d_assoc=8 \
        --l1d-hwp-type=XSCompositePrefetcher \
        --short-stride-thres=0 \
        --l2cache --l2_size=1MB --l2_assoc=8 \
        --l3cache --l3_size=16MB --l3_assoc=16 \
        --l1-to-l2-pf-hint \
        --l2-hwp-type=WorkerPrefetcher \
        --l2-to-l3-pf-hint \
        --l3-hwp-type=WorkerPrefetcher \
        --mem-type=DDR4_2400_8x8 \
        --dramsim3-ini=${dramsim3_ini} \
        --bp-type=DecoupledBPUWithFTB --enable-loop-predictor \
        $cpt_option \
        $interval_cycle_args \
        --warmup-insts-no-switch=$warmup_len \
        --maxinsts=$total_len
    check $?

    touch completed
}
export -f run



function single_run() {
    work_dir=${output_dir}/single
    rm -rf $work_dir
    mkdir -p $work_dir

    warmup_inst=$(( 20 * 10**6 ))
    max_inst=$(( 40 * 10**6 ))

    workload=$(find "${zebra_root}/checkpoints/${benchmark}" -mindepth 2 -maxdepth 2 -type f \( -name '*.zstd' -o -name '*.gz' -o -name '*.raw' \) | sort | head -n 1)
    if [[ -z "$workload" ]]; then
        echo "No checkpoint found under ${zebra_root}/checkpoints/${benchmark}"
        exit 1
    fi
    run $workload $warmup_inst $max_inst $work_dir > $work_dir/$log_file 2>&1
}
export -f single_run



function prepare_env() {
    set -x
    echo "prepare_env $@"
    all_args=("$@")
    task=${all_args[0]}
    workload=${all_args[1]}

    work_dir=$output_dir/cycles/$benchmark/$task
    echo $work_dir
    rm -rf $work_dir
    mkdir -p $work_dir
}
export -f prepare_env



function arg_wrapper() {
    prepare_env $@

    all_args=("$@")
    args=(${all_args[0]})

    k=1000
    M=$((1000 * $k))

    warmup=${args[2]}
    sample=${args[3]}

    warmup_len=$(( $warmup * $M ))
    total_len=$(( ($warmup + $sample) * $M ))

    run $workload $warmup_len $total_len $work_dir > $work_dir/$log_file 2>&1
}
export -f arg_wrapper


export workload_list="${SCRIPT_DIR}/workload_list/${benchmark}.txt"
function parallel_run() {
    # We use gnu parallel to control the parallelism.
    # If your server has 32 core and 64 SMT threads, we suggest to run with no more than 32 threads.
    export num_threads=8
    cat $workload_list | parallel -a - -j $num_threads arg_wrapper {}
}
export -f parallel_run

# single_run
parallel_run
