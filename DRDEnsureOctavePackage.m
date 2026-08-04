function DRDEnsureOctavePackage(package_name, marker_function)
%DRDENSUREOCTAVEPACKAGE Activate an Octave dependency without double load.

    if exist('OCTAVE_VERSION', 'builtin') == 0
        return;
    end
    if exist(marker_function, 'file') ~= 0
        return;
    end

    DRDConfigureOctavePackages();
    if exist(marker_function, 'file') ~= 0
        return;
    end

    pkg('load', package_name);
    if exist(marker_function, 'file') == 0
        error('Required Octave package is unavailable: %s', package_name);
    end
end
