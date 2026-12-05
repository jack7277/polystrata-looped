@echo off
rem Build strata-poly with Qwen4 Looped recurrent-core support (feat/qwen4-loop) for RTX 5080 (sm_120).
rem Needs: VS 18 BuildTools (C++ workload), CUDA 13.4 toolkit, cmake + ninja on PATH.
setlocal EnableExtensions
call "C:\Program Files (x86)\Microsoft Visual Studio\18\BuildTools\VC\Auxiliary\Build\vcvarsall.bat" x64 || exit /b 1
cmake -S "%~dp0engine" -B "%~dp0engine\build" -G Ninja ^
  -DCMAKE_BUILD_TYPE=Release ^
  -DSTRATA_ENABLE_CUDA=ON ^
  -DSTRATA_BUILD_TESTS=OFF ^
  -DCMAKE_CUDA_ARCHITECTURES=120 ^
  -DCMAKE_CUDA_RUNTIME_LIBRARY=Shared || exit /b 1
cmake --build "%~dp0engine\build" --target strata-poly --parallel || exit /b 1
echo BUILD OK: %~dp0engine\build\strata-poly.exe
