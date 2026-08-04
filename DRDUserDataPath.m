function path_value = DRDUserDataPath(file_name, create_directory)
%DRDUSERDATAPATH Return a per-user, writable application data path.

    if nargin < 1
        file_name = '';
    end
    if nargin < 2
        create_directory = true;
    end
    if ispc
        root = getenv('LOCALAPPDATA');
        if isempty(root)
            root = tempdir;
        end
        folder = fullfile(root, 'DualReflectorDesigner');
    elseif ismac
        folder = fullfile(getenv('HOME'), 'Library', ...
            'Application Support', 'DualReflectorDesigner');
    else
        root = getenv('XDG_CONFIG_HOME');
        if isempty(root)
            root = fullfile(getenv('HOME'), '.config');
        end
        folder = fullfile(root, 'dual-reflector-designer');
    end
    if create_directory && exist(folder, 'dir') == 0
        try
            mkdir(folder);
        catch
            % Restricted profiles must not prevent serial application
            % startup. Writes can use an explicitly temporary fallback.
            folder = fullfile(tempdir, 'DualReflectorDesigner');
            if exist(folder, 'dir') == 0
                mkdir(folder);
            end
        end
    end
    path_value = fullfile(folder, char(file_name));
end
