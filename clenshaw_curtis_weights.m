function [x, w] = clenshaw_curtis_weights(point_count)
%CLENSHAW_CURTIS_WEIGHTS Clenshaw-Curtis nodes and weights on [-1, 1].
%
%   [x, w] = clenshaw_curtis_weights(point_count)
%
%   point_count is the number of quadrature points, including both
%   interval endpoints. The returned nodes and weights are column vectors.

    if ~isscalar(point_count) || point_count < 2 || point_count ~= fix(point_count)
        error('point_count must be an integer greater than or equal to 2.');
    end

    interval_count = point_count - 1;
    theta = pi * (0:interval_count)' / interval_count;
    x = cos(theta);
    w = zeros(point_count, 1);

    interior = 2:interval_count;
    v = ones(interval_count - 1, 1);

    if mod(interval_count, 2) == 0
        w(1) = 1 / (interval_count^2 - 1);
        w(end) = w(1);

        for k = 1:(interval_count / 2 - 1)
            v = v - 2 * cos(2 * k * theta(interior)) / (4 * k^2 - 1);
        end

        v = v - cos(interval_count * theta(interior)) / ...
            (interval_count^2 - 1);
    else
        w(1) = 1 / interval_count^2;
        w(end) = w(1);

        for k = 1:((interval_count - 1) / 2)
            v = v - 2 * cos(2 * k * theta(interior)) / (4 * k^2 - 1);
        end
    end

    w(interior) = 2 * v / interval_count;
end
