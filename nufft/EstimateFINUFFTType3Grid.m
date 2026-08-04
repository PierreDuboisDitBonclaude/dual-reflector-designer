function estimate = EstimateFINUFFTType3Grid( ...
        source_points, target_frequencies, tolerance, upsampling_factor, ...
        backend)
%ESTIMATEFINUFFTTYPE3GRID Estimate the Double type-3 NUFFT work grid.
%
%   This reproduces the FINUFFT/cuFINUFFT type-3 grid-size rule before any
%   GPU allocation is attempted. The estimate is conservative because it
%   includes one complex Double grid but not every auxiliary work array.

    if nargin < 3 || isempty(tolerance)
        tolerance = 1e-12;
    end
    if nargin < 4 || isempty(upsampling_factor)
        upsampling_factor = 1.25;
    end
    if nargin < 5 || isempty(backend)
        backend = 'gpu';
    end
    validate_inputs(source_points, target_frequencies, tolerance, ...
        upsampling_factor, backend);

    source_half_width = ...
        (max(source_points, [], 1) - min(source_points, [], 1)) ./ 2;
    target_half_width = ...
        (max(target_frequencies, [], 1) - ...
        min(target_frequencies, [], 1)) ./ 2;
    requested_spread_width = theoretical_spread_width( ...
        tolerance, 3, 3, upsampling_factor);
    if strcmpi(backend, 'gpu')
        maximum_spread_width = 16;
    else
        maximum_spread_width = 32;
    end
    spread_width = min(requested_spread_width, maximum_spread_width);
    initial_grid_size = floor( ...
        2 .* upsampling_factor .* source_half_width .* ...
        target_half_width ./ pi + spread_width + 1);
    initial_grid_size = max(initial_grid_size, 2 .* spread_width);

    grid_size = zeros(1, 3);
    for dimension = 1:3
        grid_size(dimension) = next_even_235_smooth( ...
            initial_grid_size(dimension));
    end

    complex_grid_element_count = prod(double(grid_size));
    complex_double_grid_bytes = complex_grid_element_count * 16;

    estimate = struct();
    estimate.precision = 'double';
    estimate.tolerance = tolerance;
    estimate.upsampling_factor = upsampling_factor;
    estimate.source_half_width = source_half_width;
    estimate.target_half_width = target_half_width;
    estimate.bandwidth_product = ...
        source_half_width .* target_half_width;
    estimate.requested_spread_width = requested_spread_width;
    estimate.maximum_spread_width = maximum_spread_width;
    estimate.spread_width = spread_width;
    estimate.tolerance_is_limited = ...
        requested_spread_width > maximum_spread_width;
    estimate.initial_grid_size = initial_grid_size;
    estimate.grid_size = grid_size;
    estimate.complex_grid_element_count = complex_grid_element_count;
    estimate.complex_double_grid_bytes = complex_double_grid_bytes;
    estimate.complex_double_grid_gib = ...
        complex_double_grid_bytes / 1024^3;
end

function spread_width = theoretical_spread_width( ...
        tolerance, dimension_count, transform_type, upsampling_factor)
    tolerance_factor = 0.18 * 1.4^(dimension_count - 1);
    if transform_type == 3
        tolerance_factor = tolerance_factor * 1.4;
    end
    spread_width = ceil( ...
        log(tolerance_factor / tolerance) / ...
        (pi * sqrt(1 - 1 / upsampling_factor)) + 1);
    spread_width = max(2, min(32, spread_width));
end

function value = next_even_235_smooth(minimum_value)
    value = max(2, ceil(minimum_value));
    if mod(value, 2) ~= 0
        value = value + 1;
    end
    while ~is_235_smooth(value)
        value = value + 2;
    end
end

function result = is_235_smooth(value)
    remainder = value;
    for factor = [2, 3, 5]
        while mod(remainder, factor) == 0
            remainder = remainder / factor;
        end
    end
    result = remainder == 1;
end

function validate_inputs(source_points, target_frequencies, tolerance, ...
        upsampling_factor, backend)
    if ~isa(source_points, 'double') || size(source_points, 2) ~= 3 || ...
            any(~isfinite(source_points(:)))
        error('source_points must be a finite N-by-3 Double matrix.');
    end
    if ~isa(target_frequencies, 'double') || ...
            size(target_frequencies, 2) ~= 3 || ...
            any(~isfinite(target_frequencies(:)))
        error(['target_frequencies must be a finite M-by-3 ', ...
            'Double matrix.']);
    end
    if ~isa(tolerance, 'double') || ~isscalar(tolerance) || ...
            ~isfinite(tolerance) || tolerance <= 0 || tolerance >= 1
        error('tolerance must be a Double scalar between zero and one.');
    end
    if ~isa(upsampling_factor, 'double') || ...
            ~isscalar(upsampling_factor) || ...
            ~ismember(upsampling_factor, [1.25, 2.0])
        error('upsampling_factor must be the Double value 1.25 or 2.0.');
    end
    if ~(ischar(backend) || isstring(backend)) || ...
            ~ismember(lower(char(backend)), {'cpu', 'gpu'})
        error('backend must be cpu or gpu.');
    end
end
