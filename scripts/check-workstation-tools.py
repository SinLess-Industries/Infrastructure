#!/usr/bin/env python3
"""Smoke-test native Rust, Java, Vulkan, and CUDA on the workstation."""

import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile


RUST = 'fn main() { println!("{}", (1..=6).sum::<u32>() * 2); }\n'
JAVA = """
public class WorkstationCheck {
    public static void main(String[] args) {
        System.out.println(Integer.parseInt(args[0]) * 2);
    }
}
"""
CUDA = r"""
#include <cuda_runtime.h>
#include <cstdio>
#include <cstdlib>

static void check(cudaError_t status, const char* step) {
    if (status != cudaSuccess) {
        std::fprintf(stderr, "%s: %s\n", step, cudaGetErrorString(status));
        std::exit(1);
    }
}

__global__ void smoke(int* result) { *result = 42; }

int main() {
    int* device = nullptr;
    int host = 0;
    cudaDeviceProp properties{};
    check(cudaGetDeviceProperties(&properties, 0), "Detect CUDA device");
    check(cudaMalloc(reinterpret_cast<void**>(&device), sizeof(host)), "Allocate GPU memory");
    smoke<<<1, 1>>>(device);
    check(cudaGetLastError(), "Launch kernel");
    check(cudaDeviceSynchronize(), "Run kernel");
    check(cudaMemcpy(&host, device, sizeof(host), cudaMemcpyDeviceToHost), "Copy GPU result");
    check(cudaFree(device), "Release GPU memory");
    if (host != 42) return 1;
    std::printf("42 on %s\n", properties.name);
    return 0;
}
"""


class ProbeError(Exception):
    pass


class MissingTools(ProbeError):
    pass


def commands(*names):
    paths = [shutil.which(name) for name in names]
    missing = [name for name, path in zip(names, paths) if not path]
    if missing:
        raise MissingTools(", ".join(missing))
    return paths


def run(args, directory, env, timeout=45):
    try:
        result = subprocess.run(
            args, cwd=directory, env=env, capture_output=True, text=True,
            errors="replace", timeout=timeout, check=False,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise ProbeError(f"{Path(args[0]).name}: {exc}") from exc
    if result.returncode:
        message = (result.stderr or result.stdout).strip()
        tail = "\n".join(message.splitlines()[-8:])
        raise ProbeError(f"{Path(args[0]).name} exited {result.returncode}" + (f"\n{tail}" if tail else ""))
    return result.stdout.strip()


def expected_output(actual, expected):
    if actual != expected:
        raise ProbeError(f"expected {expected!r}, got {actual[:200]!r}")


def rust(directory, env):
    (rustc,) = commands("rustc")
    source = directory / "native.rs"
    output = directory / "rust-smoke"
    source.write_text(RUST)
    run([rustc, str(source), "-o", str(output)], directory, env)
    expected_output(run([str(output)], directory, env), "42")
    return run([rustc, "--version"], directory, env)


def java(directory, env):
    javac, java_runtime = commands("javac", "java")
    source = directory / "WorkstationCheck.java"
    source.write_text(JAVA)
    run([javac, "-d", str(directory), str(source)], directory, env)
    expected_output(run([java_runtime, "-cp", str(directory), "WorkstationCheck", "21"], directory, env), "42")
    return run([javac, "-version"], directory, env)


def vulkan(directory, env):
    vulkaninfo, smi = commands("vulkaninfo", "nvidia-smi")
    active = run([smi, "--query-gpu=name", "--format=csv,noheader"], directory, env)
    expected_devices = {line.strip().casefold() for line in active.splitlines() if line.strip()}
    summary = run([vulkaninfo, "--summary"], directory, env)
    devices = re.findall(r"^\s*deviceName\s*=\s*(.+?)\s*$", summary, flags=re.MULTILINE)
    matched = [name for name in devices if name.casefold() in expected_devices]
    if not matched:
        raise ProbeError("NVIDIA GPU not found by Vulkan; detected: " + (", ".join(devices) or "none"))
    return ", ".join(dict.fromkeys(matched))


def cuda(directory, env):
    (nvcc,) = commands("nvcc")
    source = directory / "native.cu"
    output = directory / "cuda-smoke"
    source.write_text(CUDA)
    args = [nvcc, "-arch=native", "-o", str(output), str(source)]
    # Ubuntu's CUDA 12.4 package accepts GCC 13; the system default may be newer.
    if Path(nvcc).resolve() == Path("/usr/bin/nvcc").resolve() and Path("/usr/bin/g++-13").is_file():
        args[1:1] = ["-ccbin", "/usr/bin/g++-13"]
    run(args, directory, env, timeout=90)
    result = run([str(output)], directory, env)
    if not result.startswith("42 on "):
        raise ProbeError(f"CUDA kernel produced an unexpected result: {result[:200]!r}")
    return "kernel returned " + result


def main():
    failed = False
    with tempfile.TemporaryDirectory(prefix="workstation-tools-") as temp:
        directory = Path(temp)
        env = dict(os.environ, XDG_CACHE_HOME=temp, XDG_RUNTIME_DIR=temp,
                   CUDA_CACHE_DISABLE="1", RUSTUP_AUTO_INSTALL="0")
        for name, test in (("Rust", rust), ("Java", java), ("Vulkan", vulkan), ("CUDA", cuda)):
            try:
                print(f"{name}: PASS ({test(directory, env)})", flush=True)
            except MissingTools as exc:
                print(f"{name}: NOT READY (missing {exc})", flush=True)
                failed = True
            except (ProbeError, OSError) as exc:
                print(f"{name}: FAIL ({exc})", flush=True)
                failed = True
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
