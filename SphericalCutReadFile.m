function dataset = SphericalCutReadFile(file_path)
%SPHERICALCUTREADFILE Read exactly one spherical CUT file.

    if isstring(file_path)
        file_path = char(file_path);
    end
    if ~ischar(file_path) || exist(file_path, 'file') ~= 2
        error('CUT file does not exist: %s', file_path);
    end
    file_id = fopen(file_path, 'rt');
    if file_id < 0
        error('CUT file cannot be opened: %s', file_path);
    end
    cleanup = onCleanup(@() fclose(file_id)); %#ok<NASGU>
    text_value = fread(file_id, '*char').';
    dataset = SphericalCutParseText(text_value);
    dataset.file_path = file_path;
end
