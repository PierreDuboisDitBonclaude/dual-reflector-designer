#include <math.h>

struct PtdComplex {
    double real;
    double imag;
};

__device__ __forceinline__ PtdComplex ptd_make(double real, double imag)
{
    PtdComplex value{real, imag};
    return value;
}

__device__ __forceinline__ PtdComplex ptd_add(PtdComplex a, PtdComplex b)
{
    return ptd_make(a.real + b.real, a.imag + b.imag);
}

__device__ __forceinline__ PtdComplex ptd_sub(PtdComplex a, PtdComplex b)
{
    return ptd_make(a.real - b.real, a.imag - b.imag);
}

__device__ __forceinline__ PtdComplex ptd_mul(PtdComplex a, PtdComplex b)
{
    return ptd_make(
        a.real * b.real - a.imag * b.imag,
        a.real * b.imag + a.imag * b.real);
}

__device__ __forceinline__ PtdComplex ptd_scale(PtdComplex a, double scale)
{
    return ptd_make(a.real * scale, a.imag * scale);
}

__device__ __forceinline__ PtdComplex ptd_div(PtdComplex a, PtdComplex b)
{
    const double denominator = b.real * b.real + b.imag * b.imag;
    return ptd_make(
        (a.real * b.real + a.imag * b.imag) / denominator,
        (a.imag * b.real - a.real * b.imag) / denominator);
}

__device__ __forceinline__ PtdComplex ptd_exp_i(double phase)
{
    double sine_value;
    double cosine_value;
    sincos(phase, &sine_value, &cosine_value);
    return ptd_make(cosine_value, sine_value);
}

__device__ __forceinline__ double ptd_clamp(double value)
{
    return fmax(-1.0, fmin(1.0, value));
}

__device__ __forceinline__ PtdComplex ptd_regularize(
    PtdComplex value,
    double floor_value)
{
    const double magnitude = hypot(value.real, value.imag);
    if (magnitude >= floor_value) {
        return value;
    }
    if (magnitude == 0.0) {
        return ptd_make(floor_value, 0.0);
    }
    return ptd_scale(value, floor_value / magnitude);
}

extern "C" __global__ void ptd_shore_yaghjian_f64(
    const double *target_x,
    const double *target_y,
    const double *target_z,
    const double *source_data,
    const double *tm_strength_real,
    const double *tm_strength_imag,
    const double *te_strength_real,
    const double *te_strength_imag,
    double wave_number,
    double impedance,
    double observation_radius,
    double denominator_floor,
    int propagation_mode,
    int conjugate_alpha_branch,
    int far_source_phase_sign,
    int te_phi_sign,
    int te_theta_sign,
    int calculate_electric,
    int calculate_magnetic,
    int source_count,
    int target_count,
    double *electric_x_real,
    double *electric_x_imag,
    double *electric_y_real,
    double *electric_y_imag,
    double *electric_z_real,
    double *electric_z_imag,
    double *magnetic_x_real,
    double *magnetic_x_imag,
    double *magnetic_y_real,
    double *magnetic_y_imag,
    double *magnetic_z_real,
    double *magnetic_z_imag)
{
    const int target_index = blockIdx.x * blockDim.x + threadIdx.x;
    if (target_index >= target_count) {
        return;
    }

    const double tx = target_x[target_index];
    const double ty = target_y[target_index];
    const double tz = target_z[target_index];
    PtdComplex e_x = ptd_make(0.0, 0.0);
    PtdComplex e_y = ptd_make(0.0, 0.0);
    PtdComplex e_z = ptd_make(0.0, 0.0);
    PtdComplex h_x = ptd_make(0.0, 0.0);
    PtdComplex h_y = ptd_make(0.0, 0.0);
    PtdComplex h_z = ptd_make(0.0, 0.0);
    const double inverse_four_pi = 0.079577471545947667884441881686257;

    for (int source_index = 0;
            source_index < source_count;
            ++source_index) {
        const double point_x = source_data[source_index];
        const double point_y = source_data[source_count + source_index];
        const double point_z = source_data[2 * source_count + source_index];
        double direction_x;
        double direction_y;
        double direction_z;
        double distance;
        double phase_argument;
        if (propagation_mode == 0) {
            direction_x = tx - point_x;
            direction_y = ty - point_y;
            direction_z = tz - point_z;
            distance = sqrt(
                direction_x * direction_x +
                direction_y * direction_y +
                direction_z * direction_z);
            direction_x /= distance;
            direction_y /= distance;
            direction_z /= distance;
            phase_argument = -wave_number * distance;
        } else {
            direction_x = tx;
            direction_y = ty;
            direction_z = tz;
            distance = observation_radius;
            phase_argument =
                -wave_number * observation_radius +
                static_cast<double>(far_source_phase_sign) * wave_number *
                (direction_x * point_x + direction_y * point_y +
                    direction_z * point_z);
        }
        const PtdComplex common = ptd_scale(
            ptd_exp_i(phase_argument), inverse_four_pi / distance);

        const double x_x = source_data[3 * source_count + source_index];
        const double x_y = source_data[4 * source_count + source_index];
        const double x_z = source_data[5 * source_count + source_index];
        const double y_x = source_data[6 * source_count + source_index];
        const double y_y = source_data[7 * source_count + source_index];
        const double y_z = source_data[8 * source_count + source_index];
        const double z_x = source_data[9 * source_count + source_index];
        const double z_y = source_data[10 * source_count + source_index];
        const double z_z = source_data[11 * source_count + source_index];

        const double local_x =
            direction_x * x_x + direction_y * x_y + direction_z * x_z;
        const double local_y =
            direction_x * y_x + direction_y * y_y + direction_z * y_z;
        const double cos_theta = ptd_clamp(
            direction_x * z_x + direction_y * z_y + direction_z * z_z);
        const double sin_theta = hypot(local_x, local_y);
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

        const double spectral_x =
            source_data[12 * source_count + source_index];
        const double spectral_y =
            source_data[13 * source_count + source_index];
        const double spectral_z =
            source_data[14 * source_count + source_index];
        const double cos_theta_0 =
            source_data[15 * source_count + source_index];
        const double sin_theta_0 =
            source_data[16 * source_count + source_index];
        const double cos_phi_0_half_abs =
            source_data[17 * source_count + source_index];
        const double cot_theta_0 =
            source_data[18 * source_count + source_index];
        const double cos_gamma = ptd_clamp(
            direction_x * spectral_x + direction_y * spectral_y +
            direction_z * spectral_z);
        const double mu =
            (cos_gamma - cos_theta_0 * cos_theta_0) /
            (sin_theta_0 * sin_theta_0);
        const double alpha_argument = (1.0 - mu) * 0.5;
        PtdComplex sin_alpha_half;
        if (alpha_argument >= 0.0) {
            sin_alpha_half = ptd_make(sqrt(alpha_argument), 0.0);
        } else {
            const double imaginary = sqrt(-alpha_argument);
            sin_alpha_half = ptd_make(
                0.0,
                conjugate_alpha_branch != 0 ? -imaginary : imaginary);
        }
        sin_alpha_half = ptd_regularize(
            sin_alpha_half, denominator_floor);
        const PtdComplex shared_denominator = ptd_regularize(
            ptd_add(
                ptd_make(cos_phi_0_half_abs, 0.0),
                sin_alpha_half),
            denominator_floor);

        const PtdComplex tm_strength = ptd_make(
            tm_strength_real[source_index],
            tm_strength_imag[source_index]);
        const PtdComplex tm_scalar = ptd_scale(
            ptd_div(ptd_mul(common, tm_strength), shared_denominator),
            sin_theta);
        const double theta_term =
            cos_phi * cos_theta +
            (1.0 + 2.0 * cos_phi_0_half_abs * sin_alpha_half.real) *
                sin_theta * cot_theta_0;
        const double theta_term_imaginary =
            2.0 * cos_phi_0_half_abs * sin_alpha_half.imag *
            sin_theta * cot_theta_0;
        const PtdComplex te_denominator = ptd_regularize(
            ptd_mul(sin_alpha_half, shared_denominator),
            denominator_floor);
        const PtdComplex te_strength = ptd_scale(
            ptd_make(
                te_strength_real[source_index],
                te_strength_imag[source_index]),
            impedance);
        const PtdComplex te_scalar =
            ptd_div(ptd_mul(common, te_strength), te_denominator);

        const double phi_scale =
            static_cast<double>(te_phi_sign) * sin_phi;
        const double theta_scale = static_cast<double>(te_theta_sign);
        const PtdComplex te_vector_x = ptd_make(
            phi_scale * phi_x - theta_scale * theta_term * theta_x,
            -theta_scale * theta_term_imaginary * theta_x);
        const PtdComplex te_vector_y = ptd_make(
            phi_scale * phi_y - theta_scale * theta_term * theta_y,
            -theta_scale * theta_term_imaginary * theta_y);
        const PtdComplex te_vector_z = ptd_make(
            phi_scale * phi_z - theta_scale * theta_term * theta_z,
            -theta_scale * theta_term_imaginary * theta_z);

        const PtdComplex increment_x = ptd_add(
            ptd_scale(tm_scalar, theta_x),
            ptd_mul(te_scalar, te_vector_x));
        const PtdComplex increment_y = ptd_add(
            ptd_scale(tm_scalar, theta_y),
            ptd_mul(te_scalar, te_vector_y));
        const PtdComplex increment_z = ptd_add(
            ptd_scale(tm_scalar, theta_z),
            ptd_mul(te_scalar, te_vector_z));
        e_x = ptd_add(e_x, increment_x);
        e_y = ptd_add(e_y, increment_y);
        e_z = ptd_add(e_z, increment_z);
        if (calculate_magnetic != 0) {
            h_x = ptd_add(h_x, ptd_scale(ptd_sub(
                ptd_scale(increment_z, direction_y),
                ptd_scale(increment_y, direction_z)), 1.0 / impedance));
            h_y = ptd_add(h_y, ptd_scale(ptd_sub(
                ptd_scale(increment_x, direction_z),
                ptd_scale(increment_z, direction_x)), 1.0 / impedance));
            h_z = ptd_add(h_z, ptd_scale(ptd_sub(
                ptd_scale(increment_y, direction_x),
                ptd_scale(increment_x, direction_y)), 1.0 / impedance));
        }
    }

    if (calculate_electric != 0) {
        electric_x_real[target_index] = e_x.real;
        electric_x_imag[target_index] = e_x.imag;
        electric_y_real[target_index] = e_y.real;
        electric_y_imag[target_index] = e_y.imag;
        electric_z_real[target_index] = e_z.real;
        electric_z_imag[target_index] = e_z.imag;
    }
    if (calculate_magnetic != 0) {
        magnetic_x_real[target_index] = h_x.real;
        magnetic_x_imag[target_index] = h_x.imag;
        magnetic_y_real[target_index] = h_y.real;
        magnetic_y_imag[target_index] = h_y.imag;
        magnetic_z_real[target_index] = h_z.real;
        magnetic_z_imag[target_index] = h_z.imag;
    }
}