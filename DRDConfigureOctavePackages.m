function status = DRDConfigureOctavePackages(project_dir)
%DRDCONFIGUREOCTAVEPACKAGES Load application-local Octave dependencies.
%
%   Registered Octave packages are preferred. Packaged dependencies are
%   used only as a process-local fallback. No package registry is changed.

    persistent configured_runtime configured_project configured_status

    status = struct( ...
        'is_octave', false, ...
        'runtime_version', '', ...
        'package_root', '', ...
        'loaded', {{}}, ...
        'missing', {{}}, ...
        'supported_runtime', false);

    if exist('OCTAVE_VERSION', 'builtin') == 0
        return;
    end
    status.is_octave = true;
    status.runtime_version = char(OCTAVE_VERSION);

    if nargin < 1 || isempty(project_dir)
        project_dir = fileparts(mfilename('fullpath'));
    end
    project_dir = char(project_dir);
    if ~isempty(configured_status) && ...
            strcmp(configured_runtime, status.runtime_version) && ...
            strcmp(configured_project, project_dir)
        status = configured_status;
        return;
    end

    package_root = fullfile(char(project_dir), 'runtime', ...
        'octave-packages', ['octave-', status.runtime_version]);
    status.package_root = package_root;
    status.supported_runtime = exist(package_root, 'dir') ~= 0;
    status.sources = struct();
    status.errors = struct();

    package_names = {'struct', 'parallel', 'ocl'};
    package_versions = {'1.0.18', '4.0.2', '1.2.4'};
    package_markers = {'getfields', 'parcellfun', 'oclArray'};
    registered_packages = registered_package_names();
    for package_index = 1:numel(package_names)
        package_name = package_names{package_index};
        marker_function = package_markers{package_index};

        if exist(marker_function, 'file') ~= 0
            status.loaded{end + 1} = package_name; %#ok<AGROW>
            status.sources.(package_name) = 'already-active';
            continue;
        end

        if any(strcmp(registered_packages, package_name))
            try
                pkg('load', package_name);
                if exist(marker_function, 'file') ~= 0
                    status.loaded{end + 1} = package_name; %#ok<AGROW>
                    status.sources.(package_name) = 'octave-registry';
                    continue;
                end
            catch err
                status.errors.(package_name) = err.message;
            end
        end

        package_dir = fullfile(package_root, sprintf('%s-%s', ...
            package_name, package_versions{package_index}));
        if exist(package_dir, 'dir') == 0
            status.missing{end + 1} = package_name; %#ok<AGROW>
            continue;
        end

        addpath(package_dir, '-begin');
        architecture_dir = fullfile(package_dir, ...
            'x86_64-w64-mingw32-api-v60');
        if exist(architecture_dir, 'dir') ~= 0
            addpath(architecture_dir, '-begin');
        end
        if exist(marker_function, 'file') ~= 0
            status.loaded{end + 1} = package_name; %#ok<AGROW>
            status.sources.(package_name) = 'application-local';
        else
            status.missing{end + 1} = package_name; %#ok<AGROW>
        end
    end

    configured_runtime = status.runtime_version;
    configured_project = project_dir;
    configured_status = status;
end

function names = registered_package_names()
    names = {};
    try
        package_list = pkg('list');
        for package_index = 1:numel(package_list)
            package = package_list{package_index};
            if isfield(package, 'name')
                names{end + 1} = char(package.name); %#ok<AGROW>
            end
        end
    catch
    end
end
