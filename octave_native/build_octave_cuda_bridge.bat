@echo off
setlocal EnableExtensions EnableDelayedExpansion

set "NATIVE_DIR=%~dp0"
for %%I in ("%NATIVE_DIR%..") do set "PROJECT_DIR=%%~fI"
set "BUILD_DIR=%NATIVE_DIR%build"

if defined DRD_CUDA_ROOT if exist "%DRD_CUDA_ROOT%\bin\nvcc.exe" set "CUDA_ROOT=%DRD_CUDA_ROOT%"
if not defined CUDA_ROOT (
    for /f "delims=" %%I in ('dir /b /ad /o-n "C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v*" 2^>nul') do (
        if not defined CUDA_ROOT if exist "C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\%%I\bin\nvcc.exe" set "CUDA_ROOT=C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\%%I"
    )
)
if not defined CUDA_ROOT if defined CUDA_PATH if exist "%CUDA_PATH%\bin\nvcc.exe" set "CUDA_ROOT=%CUDA_PATH%"
if not defined CUDA_ROOT (
    echo CUDA Toolkit was not found. Set CUDA_PATH to a supported installation.
    exit /b 2
)

if defined VSINSTALLDIR set "DRD_VS_ROOT=%VSINSTALLDIR%"
if not defined DRD_VS_ROOT if exist "!ProgramFiles(x86)!\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat" set "DRD_VS_ROOT=!ProgramFiles(x86)!\Microsoft Visual Studio\2022\BuildTools"
if not defined DRD_VS_ROOT if exist "!ProgramFiles(x86)!\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat" set "DRD_VS_ROOT=!ProgramFiles(x86)!\Microsoft Visual Studio\2022\Community"
if not defined DRD_VS_ROOT if exist "!ProgramFiles(x86)!\Microsoft Visual Studio\2022\Professional\VC\Auxiliary\Build\vcvars64.bat" set "DRD_VS_ROOT=!ProgramFiles(x86)!\Microsoft Visual Studio\2022\Professional"
if not defined DRD_VS_ROOT if exist "!ProgramFiles(x86)!\Microsoft Visual Studio\2022\Enterprise\VC\Auxiliary\Build\vcvars64.bat" set "DRD_VS_ROOT=!ProgramFiles(x86)!\Microsoft Visual Studio\2022\Enterprise"
if not defined DRD_VS_ROOT if exist "%ProgramW6432%\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat" set "DRD_VS_ROOT=%ProgramW6432%\Microsoft Visual Studio\2022\BuildTools"
if not defined DRD_VS_ROOT if exist "%ProgramW6432%\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat" set "DRD_VS_ROOT=%ProgramW6432%\Microsoft Visual Studio\2022\Community"
if not defined DRD_VS_ROOT if exist "%ProgramW6432%\Microsoft Visual Studio\2022\Professional\VC\Auxiliary\Build\vcvars64.bat" set "DRD_VS_ROOT=%ProgramW6432%\Microsoft Visual Studio\2022\Professional"
if not defined DRD_VS_ROOT if exist "%ProgramW6432%\Microsoft Visual Studio\2022\Enterprise\VC\Auxiliary\Build\vcvars64.bat" set "DRD_VS_ROOT=%ProgramW6432%\Microsoft Visual Studio\2022\Enterprise"
if not defined DRD_VS_ROOT (
    echo Visual Studio 2022 with the C++ workload was not found. Set VSINSTALLDIR for a non-standard installation.
    exit /b 3
)
set "VCVARS=%DRD_VS_ROOT%\VC\Auxiliary\Build\vcvars64.bat"
if not exist "%VCVARS%" (
    echo Visual Studio C++ environment script was not found: !VCVARS!
    exit /b 3
)

if defined DRD_OCTAVE_ROOT if exist "%DRD_OCTAVE_ROOT%\bin\mkoctfile.exe" set "OCTAVE_ROOT=%DRD_OCTAVE_ROOT%"
if not defined OCTAVE_ROOT (
    for /f "usebackq delims=" %%I in (`powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Get-ChildItem -LiteralPath 'C:\Program Files\GNU Octave' -Directory -Filter 'Octave-*' -ErrorAction SilentlyContinue | Sort-Object { try { [version]$_.Name.Substring(7) } catch { [version]'0.0' } } -Descending | ForEach-Object { $_.FullName }"`) do (
        if not defined OCTAVE_ROOT if exist "%%I\mingw64\bin\mkoctfile.exe" set "OCTAVE_ROOT=%%I\mingw64"
    )
)
if not defined OCTAVE_ROOT (
    echo GNU Octave was not found. Set DRD_OCTAVE_ROOT to its mingw64 directory.
    exit /b 4
)
set "MKOCTFILE=%OCTAVE_ROOT%\bin\mkoctfile.exe"

if not exist "%BUILD_DIR%" mkdir "%BUILD_DIR%"
echo Preparing native Octave CUDA bridge build...
echo   CUDA:  %CUDA_ROOT%
echo   MSVC:  %DRD_VS_ROOT%
echo   Octave: %OCTAVE_ROOT%
set "VSINSTALLDIR="
call "%VCVARS%" >nul 2>&1
where cl.exe >nul 2>&1
if errorlevel 1 (
    echo Visual Studio C++ compiler could not be activated by: !VCVARS!
    exit /b 3
)
where link.exe >nul 2>&1
if errorlevel 1 (
    echo Visual Studio linker could not be activated by: !VCVARS!
    exit /b 3
)

pushd "%PROJECT_DIR%"
"%CUDA_ROOT%\bin\nvcc.exe" -use-local-env -std=c++17 -O3 -shared ^
    -Xcompiler "/MD /EHsc" ^
    -gencode=arch=compute_75,code=sm_75 ^
    -gencode=arch=compute_80,code=sm_80 ^
    -gencode=arch=compute_86,code=sm_86 ^
    -gencode=arch=compute_89,code=sm_89 ^
    -gencode=arch=compute_90,code=sm_90 ^
    -gencode=arch=compute_120,code=sm_120 ^
    -gencode=arch=compute_120,code=compute_120 ^
    -I"third_party\finufft\include" ^
    -I"%CUDA_ROOT%\include" ^
    "octave_native\po_octave_cuda_bridge.cu" ^
    -o "octave_native\build\po_octave_cuda_bridge.dll"
set "NVCC_STATUS=%ERRORLEVEL%"
popd
if not "%NVCC_STATUS%"=="0" exit /b %NVCC_STATUS%

copy /Y "%PROJECT_DIR%\third_party\finufft_runtime\matlab\cufinufft.dll" "%BUILD_DIR%\" >nul
if errorlevel 1 exit /b 5

set "PATH=%OCTAVE_ROOT%\bin;%PATH%"
pushd "%BUILD_DIR%"
"%MKOCTFILE%" -O2 "%NATIVE_DIR%po_cuda_bridge_oct.cc"
set "BUILD_STATUS=%ERRORLEVEL%"
popd
if not "%BUILD_STATUS%"=="0" exit /b %BUILD_STATUS%

echo Native Octave CUDA bridge built in:
echo   %BUILD_DIR%
echo CUDA: %CUDA_ROOT%
echo Octave: %OCTAVE_ROOT%
exit /b 0
