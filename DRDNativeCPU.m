function varargout = DRDNativeCPU(operation, varargin)
%DRDNATIVECPU Call the separately compiled native Double CPU backend.

    [available, ~, message] = DRDNativeCPUAvailable();
    if ~available
        error('%s', message);
    end
    if exist('OCTAVE_VERSION', 'builtin') ~= 0
        [varargout{1:nargout}] = drd_native_cpu_oct(operation, varargin{:});
    else
        [varargout{1:nargout}] = drd_native_cpu_mex(operation, varargin{:});
    end
end
