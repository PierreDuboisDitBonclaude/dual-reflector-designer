function result = DRDInstallOctavePackages(package_names)
%DRDINSTALLOCTAVEPACKAGES Activate bundled application-local packages.
%
%   The public name is retained for compatibility. No package is fetched
%   from the network and no global or per-user package registry is changed.

    if exist('OCTAVE_VERSION', 'builtin') == 0
        error('Octave packages can only be installed from GNU Octave.');
    end
    if nargin < 1 || isempty(package_names)
        package_names = {'struct', 'parallel', 'ocl'};
    end
    if ischar(package_names)
        package_names = {package_names};
    end
    project_dir = fileparts(mfilename('fullpath'));
    configuration = DRDConfigureOctavePackages(project_dir);
    result = repmat(struct( ...
        'name', '', 'installed', false, 'skipped', false, ...
        'message', ''), numel(package_names), 1);

    for package_index = 1:numel(package_names)
        name = char(package_names{package_index});
        result(package_index).name = name;
        if any(strcmp(configuration.loaded, name))
            result(package_index).installed = true;
            result(package_index).message = ...
                'Bundled application-local package activated.';
            continue;
        end
        result(package_index).skipped = true;
        result(package_index).message = sprintf( ...
            'No bundled package is available for Octave %s.', ...
            configuration.runtime_version);
    end
end
