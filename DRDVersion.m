function info = DRDVersion()
%DRDVERSION Return the public application identity and release version.

    info = struct();
    info.name = 'Dual Reflector Designer';
    info.version = '0.1.0-beta.6';
    info.display_name = 'Dual Reflector Designer Beta';
    info.revision = 31;
    info.design_schema_version = 2;
end
