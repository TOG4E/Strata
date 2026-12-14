@echo off
rem Build strata-q4-lite.exe on Windows 11 specifically for:
rem   AMD Radeon RX 7900 XT (gfx1100, 20 GB) + AMD Ryzen 7 9800X3D (Zen 5, 8C/16T, AVX-512)
rem
rem Needs: Visual Studio 2022 (or 2019) Build Tools with C++ workload, Python 3.10+, CMake 3.24+, Ninja.
rem ROCm is downloaded automatically from AMD TheRock wheels (device-gfx1100 only) into .rocm-win-gfx1100.
setlocal EnableDelayedExpansion
for %%I in ("%~dp0..") do set "SRC=%%~fI"
if not defined STRATA_ROCM_VERSION set "STRATA_ROCM_VERSION=10.2.0a20260930"
if not defined STRATA_ROCM_INDEX set "STRATA_ROCM_INDEX=https://nightly.repo.amd.com/rocm/whl-next/"
if not defined ROCM_VENV set "ROCM_VENV=%SRC%\.rocm-win-gfx1100"
if not defined BUILD_DIR set "BUILD_DIR=%SRC%\build-q4lite-rx7900xt-9800x3d"

rem ---- 1. Python + ROCm TheRock wheels (gfx1100 only)
set "PY="
py -3 -c "import sys" >nul 2>nul && set "PY=py -3"
if not defined PY python -c "import sys" >nul 2>nul && set "PY=python"
if not defined PY (echo Python 3.10+ is needed & exit /b 1)
if not exist "%ROCM_VENV%\Scripts\python.exe" %PY% -m venv "%ROCM_VENV%" || exit /b 1

set "EXTRAS=libraries,devel,device-gfx1100"
set "STAMP=%ROCM_VENV%\strata-rocm.txt"
set "WANT=%STRATA_ROCM_VERSION% %EXTRAS%"
set "HAVE="
if exist "%STAMP%" set /p HAVE=<"%STAMP%"
if not "!HAVE!"=="!WANT!" if not "%STRATA_ROCM_KEEP%"=="1" (
  echo Installing ROCm %STRATA_ROCM_VERSION% [%EXTRAS%] into %ROCM_VENV% ...
  "%ROCM_VENV%\Scripts\python.exe" -m pip install --disable-pip-version-check --index-url "%STRATA_ROCM_INDEX%" "rocm[%EXTRAS%]==%STRATA_ROCM_VERSION%" || exit /b 1
  "%ROCM_VENV%\Scripts\rocm-sdk.exe" init || exit /b 1
  >"%STAMP%" echo !WANT!
)
for /f "delims=" %%R in ('"%ROCM_VENV%\Scripts\rocm-sdk.exe" path --root') do set "ROCM=%%R"
if not exist "%ROCM%\lib\llvm\bin\clang++.exe" (echo ROCm has no compiler in "%ROCM%" & exit /b 1)
set "ROCM_F=%ROCM:\=/%"
set "BITCODE=%ROCM_F%/lib/llvm/amdgcn/bitcode"

rem ---- 2. MSVC linker, CRT and Windows SDK
set "VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
set "VS="
if exist "%VSWHERE%" for /f "delims=" %%V in ('"%VSWHERE%" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath') do set "VS=%%V"
if not defined VS (echo Visual Studio Build Tools with the C++ workload are needed & exit /b 1)
call "%VS%\VC\Auxiliary\Build\vcvars64.bat" >nul || exit /b 1

set "HIP_PLATFORM=amd"
set "HIP_PATH=%ROCM%"
set "ROCM_PATH=%ROCM%"
set "PATH=%ROCM%\bin;%ROCM%\lib\llvm\bin;%PATH%"

rem ---- 3. Configure and build strata-q4-lite.exe (gfx1100 + Zen 5 9800X3D)
echo Configuring strata-q4-lite (RX 7900 XT gfx1100 + Ryzen 7 9800X3D Zen 5) ...
cmake -G Ninja -S "%SRC%\engine\src\q4lite" -B "%BUILD_DIR%" -DCMAKE_BUILD_TYPE=Release ^
  -DQ4LITE_TARGET_RX7900XT_9800X3D=ON -DQ4LITE_VENDORED_ZSTD=ON ^
  "-DCMAKE_C_COMPILER=%ROCM_F%/lib/llvm/bin/clang.exe" ^
  "-DCMAKE_CXX_COMPILER=%ROCM_F%/lib/llvm/bin/clang++.exe" ^
  "-DCMAKE_HIP_COMPILER=%ROCM_F%/lib/llvm/bin/clang++.exe" ^
  "-DCMAKE_HIP_COMPILER_ROCM_ROOT=%ROCM_F%" ^
  "-DCMAKE_PREFIX_PATH=%ROCM_F%" ^
  "-DCMAKE_HIP_FLAGS=--rocm-path=%ROCM_F% --rocm-device-lib-path=%BITCODE%" || exit /b 1

echo Building strata-q4-lite.exe ...
cmake --build "%BUILD_DIR%" --target strata-q4-lite -j %NUMBER_OF_PROCESSORS% || exit /b 1

if "%STRATA_SKIP_SELFTEST%"=="1" (
  echo Skipping live --rdna23-selftest ^(STRATA_SKIP_SELFTEST=1^).
) else (
  echo Running AVX-512 CPU MoE bit-exact self-test ...
  "%BUILD_DIR%\strata-q4-lite.exe" --rdna23-selftest || exit /b 1
)

echo.
echo Done: %BUILD_DIR%\strata-q4-lite.exe
echo Note: When running strata-q4-lite.exe directly, keep %ROCM%\bin on PATH (or drop it into your existing Strata q4-lite engine folder beside rocm\bin).
endlocal
