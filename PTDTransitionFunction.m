function value = PTDTransitionFunction(argument)
%PTDTRANSITIONFUNCTION Uniform Sommerfeld/Fresnel transition function.
%
%   F(x) = sqrt(pi*x)*exp(j*pi/4)*exp(j*x)
%          *erfc(exp(j*pi/4)*sqrt(x))
%
%   The implementation is equivalent to
%
%   F(x) = 2*j*sqrt(x)*exp(j*x)
%          *integral_{sqrt(x)}^infinity exp(-j*tau^2) d tau.
%
%   MATLAB releases without complex erf/erfc support cannot evaluate the
%   compact expression directly. For portability, small and medium
%   arguments use the defining power series of erf(z); large arguments use
%   the asymptotic erfc series. Both paths evaluate the same function.

    if ~isnumeric(argument) || any(~isfinite(argument(:))) || ...
            any(real(argument(:)) < 0) || any(abs(imag(argument(:))) > 0)
        error('PTD transition-function arguments must be finite and nonnegative.');
    end

    argument = real(argument);
    value = zeros(size(argument));
    series_rows = argument <= 20;
    if any(series_rows(:))
        x = argument(series_rows);
        z = exp(1j * pi / 4) .* sqrt(x);
        term = z;
        erf_sum = term;
        for order = 1:140
            term = term .* (-z .^ 2) ./ order;
            addition = term ./ (2 * order + 1);
            erf_sum = erf_sum + addition;
            if all(abs(addition) <= 2e-16 .* max(1, abs(erf_sum)))
                break;
            end
        end
        erfc_value = 1 - (2 / sqrt(pi)) .* erf_sum;
        value(series_rows) = sqrt(pi .* x) .* exp(1j * pi / 4) .* ...
            exp(1j .* x) .* erfc_value;
    end

    asymptotic_rows = ~series_rows;
    if any(asymptotic_rows(:))
        x = argument(asymptotic_rows);
        asymptotic_sum = ones(size(x));
        term = ones(size(x));
        for order = 1:18
            term = term .* (-(2 * order - 1)) ./ (2j .* x);
            asymptotic_sum = asymptotic_sum + term;
        end
        value(asymptotic_rows) = asymptotic_sum;
    end
    value(argument == 0) = 0;
end
