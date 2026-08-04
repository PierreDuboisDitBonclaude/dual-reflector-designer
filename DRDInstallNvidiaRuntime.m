function result = DRDInstallNvidiaRuntime(options)
%DRDINSTALLNVIDIARUNTIME Download verified NVIDIA CUDA runtime components.
%
%   result = DRDInstallNvidiaRuntime(struct( ...
%       'accept_nvidia_license', true))
%
%   The caller must record explicit acceptance of the NVIDIA CUDA EULA.
%   Files are installed application-locally; no administrator rights or
%   permanent PATH changes are used.

    if nargin < 1 || isempty(options)
        options = struct();
    end
    if ~isstruct(options)
        error('NVIDIA runtime options must be supplied as a struct.');
    end
    accepted = false;
    if isfield(options, 'accept_nvidia_license')
        accepted = isscalar(options.accept_nvidia_license) && ...
            logical(options.accept_nvidia_license);
    end
    if ~accepted
        error(['Explicit NVIDIA CUDA EULA acceptance is required. ', ...
            'See https://docs.nvidia.com/cuda/eula/.']);
    end
    if ~ispc
        error('The bundled NVIDIA runtime installer currently supports Windows x64.');
    end

    project_dir = fileparts(mfilename('fullpath'));
    script_path = fullfile(project_dir, ...
        'tools', 'Install-DRDNvidiaRuntime.ps1');
    if exist(script_path, 'file') == 0
        error('The NVIDIA runtime installation helper is missing.');
    end
    system_root = getenv('SystemRoot');
    powershell = fullfile(system_root, ...
        'System32', 'WindowsPowerShell', 'v1.0', 'powershell.exe');
    if exist(powershell, 'file') == 0
        powershell = 'powershell.exe';
    end
    command = sprintf([ ...
        '"%s" -NoLogo -NoProfile -NonInteractive ', ...
        '-ExecutionPolicy Bypass -File "%s" ', ...
        '-InstallRoot "%s" -AcceptNvidiaLicense'], ...
        quote_argument(powershell), quote_argument(script_path), ...
        quote_argument(project_dir));
    [exit_code, output] = system(command);
    if exit_code ~= 0
        error('NVIDIA runtime installation failed (code %d):\n%s', ...
            exit_code, strtrim(output));
    end

    runtime = DRDConfigureNativeRuntime(project_dir);
    result = struct();
    result.installed = runtime.nvidia_runtime_complete;
    result.runtime_dir = runtime.nvidia_dir;
    result.output = strtrim(output);
    if ~result.installed
        error(['The download helper completed, but the required NVIDIA ', ...
            'runtime DLLs were not found.']);
    end
end

function value = quote_argument(value)
    value = strrep(char(value), '"', '""');
end
