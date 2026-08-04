#ifndef DRD_NATIVE_CPU_CORE_HPP
#define DRD_NATIVE_CPU_CORE_HPP

#include <atomic>
#include <algorithm>
#include <cmath>
#include <complex>
#include <cstddef>
#include <stdexcept>
#include <thread>
#include <vector>

namespace drd_native_cpu {

using Complex = std::complex<double>;

constexpr double kPi = 3.141592653589793238462643383279502884;

inline std::size_t offset(std::size_t row, std::size_t column,
                          std::size_t row_count) {
    return row + column * row_count;
}

inline int effective_thread_count(int requested_threads) {
    if (requested_threads == 1) {
        return 1;
    }
    if (requested_threads > 1) {
        return requested_threads;
    }
    const unsigned int detected = std::thread::hardware_concurrency();
    return detected == 0 ? 1 : static_cast<int>(detected);
}

inline void portable_sincos(double argument, double& sine_value,
                            double& cosine_value) {
    // Cody-Waite reduction is accurate in the phase range encountered by
    // the reflector solver. Extreme arguments retain the platform libm.
    if (!std::isfinite(argument) || std::abs(argument) > 1.0e6) {
        sine_value = std::sin(argument);
        cosine_value = std::cos(argument);
        return;
    }
    constexpr double inverse_half_pi =
        6.36619772367581382433e-01;
    constexpr double half_pi_high =
        1.57079632673412561417e+00;
    constexpr double half_pi_tail =
        6.07710050650619224932e-11;
    const double quadrant_value = std::nearbyint(
        argument * inverse_half_pi);
    const double reduced =
        (argument - quadrant_value * half_pi_high) -
        quadrant_value * half_pi_tail;
    const double square = reduced * reduced;

    constexpr double s1 = -1.66666666666666324348e-01;
    constexpr double s2 =  8.33333333332248946124e-03;
    constexpr double s3 = -1.98412698298579493134e-04;
    constexpr double s4 =  2.75573137070700676789e-06;
    constexpr double s5 = -2.50507602534068634195e-08;
    constexpr double s6 =  1.58969099521155010221e-10;
    constexpr double c1 =  4.16666666666666019037e-02;
    constexpr double c2 = -1.38888888888741095749e-03;
    constexpr double c3 =  2.48015872894767294178e-05;
    constexpr double c4 = -2.75573143513906633035e-07;
    constexpr double c5 =  2.08757232129817482790e-09;
    constexpr double c6 = -1.13596475577881948265e-11;
    const double reduced_sine = reduced + reduced * square *
        (s1 + square * (s2 + square * (s3 + square *
        (s4 + square * (s5 + square * s6)))));
    const double reduced_cosine = 1.0 - 0.5 * square + square * square *
        (c1 + square * (c2 + square * (c3 + square *
        (c4 + square * (c5 + square * c6)))));

    long long quadrant = static_cast<long long>(quadrant_value) % 4;
    if (quadrant < 0) {
        quadrant += 4;
    }
    if (quadrant == 0) {
        sine_value = reduced_sine;
        cosine_value = reduced_cosine;
    } else if (quadrant == 1) {
        sine_value = reduced_cosine;
        cosine_value = -reduced_sine;
    } else if (quadrant == 2) {
        sine_value = -reduced_sine;
        cosine_value = -reduced_cosine;
    } else {
        sine_value = -reduced_cosine;
        cosine_value = reduced_sine;
    }
}

template <typename Function>
inline void parallel_for(std::size_t item_count, int requested_threads,
                         const Function& function) {
    const std::size_t thread_count = std::min<std::size_t>(item_count,
        static_cast<std::size_t>(std::max(1,
            effective_thread_count(requested_threads))));
    if (thread_count <= 1) {
        for (std::size_t index = 0; index < item_count; ++index) {
            function(index);
        }
        return;
    }

    std::vector<std::thread> workers;
    workers.reserve(thread_count);
    const std::size_t base_count = item_count / thread_count;
    const std::size_t remainder = item_count % thread_count;
    std::size_t begin = 0;
    for (std::size_t thread_index = 0;
         thread_index < thread_count; ++thread_index) {
        const std::size_t local_count = base_count +
            (thread_index < remainder ? 1 : 0);
        const std::size_t end = begin + local_count;
        workers.emplace_back([begin, end, &function]() {
            for (std::size_t index = begin; index < end; ++index) {
                function(index);
            }
        });
        begin = end;
    }
    for (std::thread& worker : workers) {
        worker.join();
    }
}

inline void green_fields(const double* observation_points,
                         std::size_t observation_count,
                         const double* source_points,
                         std::size_t source_count,
                         const Complex* source_current,
                         const double* integration_weight,
                         double k, double frequency_hz, double mu_0,
                         bool calculate_electric, int requested_threads,
                         Complex* electric_field,
                         Complex* magnetic_field) {
    if (observation_count == 0 || source_count == 0) {
        throw std::invalid_argument("Green dimensions must be positive.");
    }
    if (!(k > 0.0) || !(frequency_hz > 0.0) || !(mu_0 > 0.0)) {
        throw std::invalid_argument("Green physical constants must be positive.");
    }

    const Complex imaginary_unit(0.0, 1.0);
    const Complex omega_mu_factor =
        -imaginary_unit * (2.0 * kPi * frequency_hz) * mu_0;
    const double inverse_k_squared = 1.0 / (k * k);
    std::atomic<bool> coincident_points(false);

    parallel_for(observation_count, requested_threads,
                 [&](std::size_t observation_index) {
        Complex hx(0.0, 0.0), hy(0.0, 0.0), hz(0.0, 0.0);
        Complex ex(0.0, 0.0), ey(0.0, 0.0), ez(0.0, 0.0);
        const double ox = observation_points[offset(
            observation_index, 0, observation_count)];
        const double oy = observation_points[offset(
            observation_index, 1, observation_count)];
        const double oz = observation_points[offset(
            observation_index, 2, observation_count)];

        for (std::size_t source_index = 0;
             source_index < source_count; ++source_index) {
            const double dx = ox - source_points[offset(
                source_index, 0, source_count)];
            const double dy = oy - source_points[offset(
                source_index, 1, source_count)];
            const double dz = oz - source_points[offset(
                source_index, 2, source_count)];
            const double distance_squared = dx * dx + dy * dy + dz * dz;
            if (!(distance_squared > 0.0)) {
                coincident_points.store(true, std::memory_order_relaxed);
                continue;
            }

            const double distance = std::sqrt(distance_squared);
            const double inverse_distance = 1.0 / distance;
            const double direction_x = dx * inverse_distance;
            const double direction_y = dy * inverse_distance;
            const double direction_z = dz * inverse_distance;
            const double phase = k * distance;
            const Complex phase_kernel(
                std::cos(phase) / (4.0 * kPi),
                -std::sin(phase) / (4.0 * kPi));
            const Complex g1 = -phase_kernel *
                Complex(1.0, phase) * inverse_distance * inverse_distance;
            const Complex gradient_x = g1 * direction_x;
            const Complex gradient_y = g1 * direction_y;
            const Complex gradient_z = g1 * direction_z;
            const double weight = integration_weight[source_index];
            const Complex jx = source_current[offset(
                source_index, 0, source_count)];
            const Complex jy = source_current[offset(
                source_index, 1, source_count)];
            const Complex jz = source_current[offset(
                source_index, 2, source_count)];
            const Complex weighted_jx = jx * weight;
            const Complex weighted_jy = jy * weight;
            const Complex weighted_jz = jz * weight;

            hx += gradient_y * weighted_jz - gradient_z * weighted_jy;
            hy += gradient_z * weighted_jx - gradient_x * weighted_jz;
            hz += gradient_x * weighted_jy - gradient_y * weighted_jx;

            if (calculate_electric) {
                const Complex g = phase_kernel * inverse_distance;
                const Complex g2 = phase_kernel *
                    Complex(2.0 - phase * phase, 2.0 * phase) *
                    inverse_distance * inverse_distance * inverse_distance;
                const Complex radial_derivative = g1 * inverse_distance;
                const Complex radial_current =
                    direction_x * jx + direction_y * jy + direction_z * jz;

                const Complex radial_x = direction_x * radial_current;
                const Complex radial_y = direction_y * radial_current;
                const Complex radial_z = direction_z * radial_current;
                const Complex dyadic_x = g * jx +
                    (g2 * radial_x + radial_derivative * (jx - radial_x)) *
                    inverse_k_squared;
                const Complex dyadic_y = g * jy +
                    (g2 * radial_y + radial_derivative * (jy - radial_y)) *
                    inverse_k_squared;
                const Complex dyadic_z = g * jz +
                    (g2 * radial_z + radial_derivative * (jz - radial_z)) *
                    inverse_k_squared;
                ex += omega_mu_factor * dyadic_x * weight;
                ey += omega_mu_factor * dyadic_y * weight;
                ez += omega_mu_factor * dyadic_z * weight;
            }
        }

        magnetic_field[offset(observation_index, 0, observation_count)] = hx;
        magnetic_field[offset(observation_index, 1, observation_count)] = hy;
        magnetic_field[offset(observation_index, 2, observation_count)] = hz;
        if (calculate_electric) {
            electric_field[offset(observation_index, 0, observation_count)] = ex;
            electric_field[offset(observation_index, 1, observation_count)] = ey;
            electric_field[offset(observation_index, 2, observation_count)] = ez;
        }
    });

    if (coincident_points.load(std::memory_order_relaxed)) {
        throw std::invalid_argument(
            "Source and observation points must not coincide.");
    }
}

inline void far_field(const double* directions,
                      std::size_t direction_count,
                      const double* source_points,
                      std::size_t source_count,
                      const Complex* weighted_currents,
                      double k, Complex common_factor,
                      int requested_threads, Complex* electric_field) {
    if (direction_count == 0 || source_count == 0) {
        throw std::invalid_argument("Far-field dimensions must be positive.");
    }
    parallel_for(direction_count, requested_threads,
                 [&](std::size_t direction_index) {
        const double ux = directions[offset(direction_index, 0, direction_count)];
        const double uy = directions[offset(direction_index, 1, direction_count)];
        const double uz = directions[offset(direction_index, 2, direction_count)];
#if defined(_MSC_VER)
        Complex current_x(0.0, 0.0);
        Complex current_y(0.0, 0.0);
        Complex current_z(0.0, 0.0);
#else
        double current_x_real = 0.0, current_x_imaginary = 0.0;
        double current_y_real = 0.0, current_y_imaginary = 0.0;
        double current_z_real = 0.0, current_z_imaginary = 0.0;
#endif

        for (std::size_t source_index = 0;
             source_index < source_count; ++source_index) {
            const double phase = k * (
                ux * source_points[offset(source_index, 0, source_count)] +
                uy * source_points[offset(source_index, 1, source_count)] +
                uz * source_points[offset(source_index, 2, source_count)]);
            double phase_sine;
            double phase_cosine;
            portable_sincos(phase, phase_sine, phase_cosine);
#if defined(_MSC_VER)
            const Complex phase_kernel(phase_cosine, phase_sine);
            current_x += phase_kernel * weighted_currents[offset(
                source_index, 0, source_count)];
            current_y += phase_kernel * weighted_currents[offset(
                source_index, 1, source_count)];
            current_z += phase_kernel * weighted_currents[offset(
                source_index, 2, source_count)];
#else
            const Complex& weighted_x = weighted_currents[offset(
                source_index, 0, source_count)];
            const Complex& weighted_y = weighted_currents[offset(
                source_index, 1, source_count)];
            const Complex& weighted_z = weighted_currents[offset(
                source_index, 2, source_count)];
            current_x_real += phase_cosine * weighted_x.real() -
                phase_sine * weighted_x.imag();
            current_x_imaginary += phase_sine * weighted_x.real() +
                phase_cosine * weighted_x.imag();
            current_y_real += phase_cosine * weighted_y.real() -
                phase_sine * weighted_y.imag();
            current_y_imaginary += phase_sine * weighted_y.real() +
                phase_cosine * weighted_y.imag();
            current_z_real += phase_cosine * weighted_z.real() -
                phase_sine * weighted_z.imag();
            current_z_imaginary += phase_sine * weighted_z.real() +
                phase_cosine * weighted_z.imag();
#endif
        }

#if !defined(_MSC_VER)
        const Complex current_x(current_x_real, current_x_imaginary);
        const Complex current_y(current_y_real, current_y_imaginary);
        const Complex current_z(current_z_real, current_z_imaginary);
#endif
        const Complex radial_current =
            ux * current_x + uy * current_y + uz * current_z;
        electric_field[offset(direction_index, 0, direction_count)] =
            common_factor * (current_x - ux * radial_current);
        electric_field[offset(direction_index, 1, direction_count)] =
            common_factor * (current_y - uy * radial_current);
        electric_field[offset(direction_index, 2, direction_count)] =
            common_factor * (current_z - uz * radial_current);
    });
}

inline double clamp_unit(double value) {
    return std::max(-1.0, std::min(1.0, value));
}

inline Complex regularize_complex(Complex value, double floor_value) {
    const double magnitude = std::abs(value);
    if (magnitude >= floor_value) {
        return value;
    }
    if (magnitude == 0.0) {
        return Complex(floor_value, 0.0);
    }
    return value * (floor_value / magnitude);
}

inline void ptd_fields(const double* targets, std::size_t target_count,
                       const double* source_data, std::size_t source_count,
                       const Complex* tm_strength,
                       const Complex* te_strength,
                       double wave_number, double impedance,
                       double observation_radius, double denominator_floor,
                       bool far_mode, bool conjugate_alpha_branch,
                       int far_source_phase_sign, int te_phi_sign,
                       int te_theta_sign, bool calculate_electric,
                       bool calculate_magnetic, int requested_threads,
                       Complex* electric_field, Complex* magnetic_field) {
    if (target_count == 0 || source_count == 0) {
        throw std::invalid_argument("PTD dimensions must be positive.");
    }
    if (!(wave_number > 0.0) || !(impedance > 0.0) ||
        !(observation_radius > 0.0) || !(denominator_floor > 0.0)) {
        throw std::invalid_argument("PTD physical constants must be positive.");
    }

    const double inverse_four_pi = 1.0 / (4.0 * kPi);
    const double inverse_impedance = 1.0 / impedance;
    std::atomic<bool> coincident_points(false);

    parallel_for(target_count, requested_threads,
                 [&](std::size_t target_index) {
        const double target_x = targets[offset(target_index, 0, target_count)];
        const double target_y = targets[offset(target_index, 1, target_count)];
        const double target_z = targets[offset(target_index, 2, target_count)];
        Complex e_x(0.0, 0.0), e_y(0.0, 0.0), e_z(0.0, 0.0);
        Complex h_x(0.0, 0.0), h_y(0.0, 0.0), h_z(0.0, 0.0);

        for (std::size_t source_index = 0;
             source_index < source_count; ++source_index) {
            const double point_x = source_data[offset(
                source_index, 0, source_count)];
            const double point_y = source_data[offset(
                source_index, 1, source_count)];
            const double point_z = source_data[offset(
                source_index, 2, source_count)];
            double direction_x;
            double direction_y;
            double direction_z;
            double distance;
            Complex common;
            if (!far_mode) {
                direction_x = target_x - point_x;
                direction_y = target_y - point_y;
                direction_z = target_z - point_z;
                const double distance_squared =
                    direction_x * direction_x +
                    direction_y * direction_y +
                    direction_z * direction_z;
                if (!(distance_squared > 0.0)) {
                    coincident_points.store(true, std::memory_order_relaxed);
                    continue;
                }
                distance = std::sqrt(distance_squared);
                const double inverse_distance = 1.0 / distance;
                direction_x *= inverse_distance;
                direction_y *= inverse_distance;
                direction_z *= inverse_distance;
                const double phase = wave_number * distance;
                double phase_sine;
                double phase_cosine;
                portable_sincos(phase, phase_sine, phase_cosine);
                common = Complex(phase_cosine, -phase_sine) *
                    (inverse_four_pi * inverse_distance);
            } else {
                direction_x = target_x;
                direction_y = target_y;
                direction_z = target_z;
                distance = observation_radius;
                const double radial_phase = wave_number * observation_radius;
                const double source_phase =
                    static_cast<double>(far_source_phase_sign) * wave_number *
                    (direction_x * point_x + direction_y * point_y +
                     direction_z * point_z);
                double radial_sine;
                double radial_cosine;
                double source_sine;
                double source_cosine;
                portable_sincos(
                    radial_phase, radial_sine, radial_cosine);
                portable_sincos(
                    source_phase, source_sine, source_cosine);
                const Complex radial_kernel(radial_cosine, -radial_sine);
                const Complex source_kernel(source_cosine, source_sine);
                common = radial_kernel * source_kernel *
                    (inverse_four_pi / observation_radius);
            }

            const double x_x = source_data[offset(source_index, 3, source_count)];
            const double x_y = source_data[offset(source_index, 4, source_count)];
            const double x_z = source_data[offset(source_index, 5, source_count)];
            const double y_x = source_data[offset(source_index, 6, source_count)];
            const double y_y = source_data[offset(source_index, 7, source_count)];
            const double y_z = source_data[offset(source_index, 8, source_count)];
            const double z_x = source_data[offset(source_index, 9, source_count)];
            const double z_y = source_data[offset(source_index, 10, source_count)];
            const double z_z = source_data[offset(source_index, 11, source_count)];

            const double local_x = direction_x * x_x + direction_y * x_y +
                direction_z * x_z;
            const double local_y = direction_x * y_x + direction_y * y_y +
                direction_z * y_z;
            const double cos_theta = clamp_unit(
                direction_x * z_x + direction_y * z_y + direction_z * z_z);
            const double sin_theta = std::hypot(local_x, local_y);
            double cos_phi = 1.0;
            double sin_phi = 0.0;
            if (sin_theta != 0.0) {
                cos_phi = local_x / sin_theta;
                sin_phi = local_y / sin_theta;
            }

            const double theta_x =
                cos_theta * cos_phi * x_x + cos_theta * sin_phi * y_x -
                sin_theta * z_x;
            const double theta_y =
                cos_theta * cos_phi * x_y + cos_theta * sin_phi * y_y -
                sin_theta * z_y;
            const double theta_z =
                cos_theta * cos_phi * x_z + cos_theta * sin_phi * y_z -
                sin_theta * z_z;
            const double phi_x = -sin_phi * x_x + cos_phi * y_x;
            const double phi_y = -sin_phi * x_y + cos_phi * y_y;
            const double phi_z = -sin_phi * x_z + cos_phi * y_z;

            const double spectral_x = source_data[offset(
                source_index, 12, source_count)];
            const double spectral_y = source_data[offset(
                source_index, 13, source_count)];
            const double spectral_z = source_data[offset(
                source_index, 14, source_count)];
            const double cos_theta_0 = source_data[offset(
                source_index, 15, source_count)];
            const double sin_theta_0 = source_data[offset(
                source_index, 16, source_count)];
            const double cos_phi_0_half_abs = source_data[offset(
                source_index, 17, source_count)];
            const double cot_theta_0 = source_data[offset(
                source_index, 18, source_count)];
            const double cos_gamma = clamp_unit(
                direction_x * spectral_x + direction_y * spectral_y +
                direction_z * spectral_z);
            const double mu =
                (cos_gamma - cos_theta_0 * cos_theta_0) /
                (sin_theta_0 * sin_theta_0);
            const double alpha_argument = (1.0 - mu) * 0.5;
            Complex sin_alpha_half;
            if (alpha_argument >= 0.0) {
                sin_alpha_half = Complex(std::sqrt(alpha_argument), 0.0);
            } else {
                const double imaginary = std::sqrt(-alpha_argument);
                sin_alpha_half = Complex(0.0,
                    conjugate_alpha_branch ? -imaginary : imaginary);
            }
            sin_alpha_half = regularize_complex(
                sin_alpha_half, denominator_floor);
            const Complex shared_denominator = regularize_complex(
                Complex(cos_phi_0_half_abs, 0.0) + sin_alpha_half,
                denominator_floor);

            // Preserve the operand order of PTDShoreYaghjianBlock.m.
            const Complex tm_ratio = sin_theta / shared_denominator;
            const Complex tm_scalar = common *
                (tm_ratio * tm_strength[source_index]);
            const Complex theta_term =
                Complex(cos_phi * cos_theta, 0.0) +
                (Complex(1.0, 0.0) +
                 2.0 * cos_phi_0_half_abs * sin_alpha_half) *
                    (sin_theta * cot_theta_0);
            const Complex te_denominator = regularize_complex(
                sin_alpha_half * shared_denominator, denominator_floor);
            const Complex te_ratio = Complex(1.0, 0.0) / te_denominator;
            const Complex te_scalar = common *
                (te_ratio * (impedance * te_strength[source_index]));
            const Complex te_x = static_cast<double>(te_phi_sign) *
                    sin_phi * phi_x -
                static_cast<double>(te_theta_sign) * theta_term * theta_x;
            const Complex te_y = static_cast<double>(te_phi_sign) *
                    sin_phi * phi_y -
                static_cast<double>(te_theta_sign) * theta_term * theta_y;
            const Complex te_z = static_cast<double>(te_phi_sign) *
                    sin_phi * phi_z -
                static_cast<double>(te_theta_sign) * theta_term * theta_z;

            const Complex increment_x = tm_scalar * theta_x + te_scalar * te_x;
            const Complex increment_y = tm_scalar * theta_y + te_scalar * te_y;
            const Complex increment_z = tm_scalar * theta_z + te_scalar * te_z;
            e_x += increment_x;
            e_y += increment_y;
            e_z += increment_z;
            if (calculate_magnetic) {
                h_x += (direction_y * increment_z -
                    direction_z * increment_y) * inverse_impedance;
                h_y += (direction_z * increment_x -
                    direction_x * increment_z) * inverse_impedance;
                h_z += (direction_x * increment_y -
                    direction_y * increment_x) * inverse_impedance;
            }
        }

        if (calculate_electric) {
            electric_field[offset(target_index, 0, target_count)] = e_x;
            electric_field[offset(target_index, 1, target_count)] = e_y;
            electric_field[offset(target_index, 2, target_count)] = e_z;
        }
        if (calculate_magnetic) {
            magnetic_field[offset(target_index, 0, target_count)] = h_x;
            magnetic_field[offset(target_index, 1, target_count)] = h_y;
            magnetic_field[offset(target_index, 2, target_count)] = h_z;
        }
    });

    if (coincident_points.load(std::memory_order_relaxed)) {
        throw std::invalid_argument(
            "PTD source and observation points must not coincide.");
    }
}

}  // namespace drd_native_cpu

#endif
