#!/usr/bin/env python3

import math
import os
import subprocess


def gen_gcpt_list(benchmark):
    # 设置文件路径信息
    search_dir = f"/home/xiongtianyu/xs/NEMU/parallel_result/checkpoint/{benchmark}"
    output_file = f"/home/xiongtianyu/xs/gem5/util/zebra/workload_list/{benchmark}.txt"

    # 根据物理核心数量设置进程batch_size
    core_num = 24
    batch_size = math.ceil(benchmark_size[benchmark] / core_num)

    # 找到所有数字命名的目录
    dirs = subprocess.check_output(['find', search_dir, '-type', 'd', '-name', '[0-9]*'],
                                   universal_newlines=True).split('\n')[:-1]

    # 处理每个目录
    entries = []
    for dir in dirs:
        zstd_file = subprocess.check_output(['find', dir, '-maxdepth', '1', '-name', '*.zstd'],
                                            universal_newlines=True).strip()
        if zstd_file:
            part_number = os.path.basename(dir)
            entries.append([f"part{part_number}", zstd_file, '20', str(batch_size * 20)])

    # 根据第一列（part 编号）对条目进行排序
    entries.sort(key=lambda x: int(x[0][4:]))

    # 将排序后的条目写入输出文件
    with open(output_file, 'w') as outfile:
        for index, entry in enumerate(entries, start=1):
            entry[0] = f"part{index}"
            outfile.write(' '.join(entry) + '\n')


if __name__ == "__main__":
    benchmarks = ["perlbench_checkspam", "bzip2_chicken", "gcc_166", "bwaves", "gamess_cytosine", "milc", "mcf"]
    benchmark_size = {
        "perlbench_checkspam": 54819,
        "bzip2_chicken": 9040,
        "gcc_166": 3694,
        "bwaves": 65381,
        "gamess_cytosine": 63236,
        "milc": 39882,
        "mcf": 13985
    }
    # 设置benchmark
    benchmark = benchmarks[6]
    gen_gcpt_list(benchmark)
