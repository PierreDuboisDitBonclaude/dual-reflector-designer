#include <math.h>

__device__ __forceinline__ void accumulate_source(
    const double direction_x,
    const double direction_y,
    const double direction_z,
    const double point_x,
    const double point_y,
    const double point_z,
    const double current_x_real,
    const double current_x_imag,
    const double current_y_real,
    const double current_y_imag,
    const double current_z_real,
    const double current_z_imag,
    const double wave_number,
    double *sum_x_real,
    double *sum_x_imag,
    double *sum_y_real,
    double *sum_y_imag,
    double *sum_z_real,
    double *sum_z_imag)
{
    const double phase = wave_number * (
        direction_x * point_x +
        direction_y * point_y +
        direction_z * point_z);
    double sine_value;
    double cosine_value;
    sincos(phase, &sine_value, &cosine_value);

    *sum_x_real += cosine_value * current_x_real -
        sine_value * current_x_imag;
    *sum_x_imag += sine_value * current_x_real +
        cosine_value * current_x_imag;
    *sum_y_real += cosine_value * current_y_real -
        sine_value * current_y_imag;
    *sum_y_imag += sine_value * current_y_real +
        cosine_value * current_y_imag;
    *sum_z_real += cosine_value * current_z_real -
        sine_value * current_z_imag;
    *sum_z_imag += sine_value * current_z_real +
        cosine_value * current_z_imag;
}

__device__ __forceinline__ void write_transverse_field(
    const int direction_index,
    const double direction_x,
    const double direction_y,
    const double direction_z,
    const double sum_x_real,
    const double sum_x_imag,
    const double sum_y_real,
    const double sum_y_imag,
    const double sum_z_real,
    const double sum_z_imag,
    const double common_factor_real,
    const double common_factor_imag,
    double *field_x_real,
    double *field_x_imag,
    double *field_y_real,
    double *field_y_imag,
    double *field_z_real,
    double *field_z_imag)
{
    const double radial_real =
        direction_x * sum_x_real +
        direction_y * sum_y_real +
        direction_z * sum_z_real;
    const double radial_imag =
        direction_x * sum_x_imag +
        direction_y * sum_y_imag +
        direction_z * sum_z_imag;

    const double transverse_x_real =
        sum_x_real - radial_real * direction_x;
    const double transverse_x_imag =
        sum_x_imag - radial_imag * direction_x;
    const double transverse_y_real =
        sum_y_real - radial_real * direction_y;
    const double transverse_y_imag =
        sum_y_imag - radial_imag * direction_y;
    const double transverse_z_real =
        sum_z_real - radial_real * direction_z;
    const double transverse_z_imag =
        sum_z_imag - radial_imag * direction_z;

    field_x_real[direction_index] =
        common_factor_real * transverse_x_real -
        common_factor_imag * transverse_x_imag;
    field_x_imag[direction_index] =
        common_factor_real * transverse_x_imag +
        common_factor_imag * transverse_x_real;
    field_y_real[direction_index] =
        common_factor_real * transverse_y_real -
        common_factor_imag * transverse_y_imag;
    field_y_imag[direction_index] =
        common_factor_real * transverse_y_imag +
        common_factor_imag * transverse_y_real;
    field_z_real[direction_index] =
        common_factor_real * transverse_z_real -
        common_factor_imag * transverse_z_imag;
    field_z_imag[direction_index] =
        common_factor_real * transverse_z_imag +
        common_factor_imag * transverse_z_real;
}

extern "C" __global__ void po_farfield_direct_f64(
    const double *direction_x,
    const double *direction_y,
    const double *direction_z,
    const double *point_x,
    const double *point_y,
    const double *point_z,
    const double *current_x_real,
    const double *current_x_imag,
    const double *current_y_real,
    const double *current_y_imag,
    const double *current_z_real,
    const double *current_z_imag,
    const double wave_number,
    const double common_factor_real,
    const double common_factor_imag,
    const int source_count,
    const int direction_count,
    double *field_x_real,
    double *field_x_imag,
    double *field_y_real,
    double *field_y_imag,
    double *field_z_real,
    double *field_z_imag)
{
    const int direction_index =
        blockIdx.x * blockDim.x + threadIdx.x;
    if (direction_index >= direction_count) {
        return;
    }

    const double dx = direction_x[direction_index];
    const double dy = direction_y[direction_index];
    const double dz = direction_z[direction_index];
    double sum_x_real = 0.0;
    double sum_x_imag = 0.0;
    double sum_y_real = 0.0;
    double sum_y_imag = 0.0;
    double sum_z_real = 0.0;
    double sum_z_imag = 0.0;

    for (int source_index = 0;
            source_index < source_count;
            ++source_index) {
        accumulate_source(
            dx, dy, dz,
            point_x[source_index],
            point_y[source_index],
            point_z[source_index],
            current_x_real[source_index],
            current_x_imag[source_index],
            current_y_real[source_index],
            current_y_imag[source_index],
            current_z_real[source_index],
            current_z_imag[source_index],
            wave_number,
            &sum_x_real, &sum_x_imag,
            &sum_y_real, &sum_y_imag,
            &sum_z_real, &sum_z_imag);
    }

    write_transverse_field(
        direction_index, dx, dy, dz,
        sum_x_real, sum_x_imag,
        sum_y_real, sum_y_imag,
        sum_z_real, sum_z_imag,
        common_factor_real, common_factor_imag,
        field_x_real, field_x_imag,
        field_y_real, field_y_imag,
        field_z_real, field_z_imag);
}

extern "C" __global__ void po_farfield_tiled_f64(
    const double *direction_x,
    const double *direction_y,
    const double *direction_z,
    const double *point_x,
    const double *point_y,
    const double *point_z,
    const double *current_x_real,
    const double *current_x_imag,
    const double *current_y_real,
    const double *current_y_imag,
    const double *current_z_real,
    const double *current_z_imag,
    const double wave_number,
    const double common_factor_real,
    const double common_factor_imag,
    const int source_count,
    const int direction_count,
    double *field_x_real,
    double *field_x_imag,
    double *field_y_real,
    double *field_y_imag,
    double *field_z_real,
    double *field_z_imag)
{
    extern __shared__ double shared_values[];
    const int lane = threadIdx.x;
    const int tile_size = blockDim.x;
    double *shared_point_x = shared_values;
    double *shared_point_y = shared_point_x + tile_size;
    double *shared_point_z = shared_point_y + tile_size;
    double *shared_current_x_real = shared_point_z + tile_size;
    double *shared_current_x_imag = shared_current_x_real + tile_size;
    double *shared_current_y_real = shared_current_x_imag + tile_size;
    double *shared_current_y_imag = shared_current_y_real + tile_size;
    double *shared_current_z_real = shared_current_y_imag + tile_size;
    double *shared_current_z_imag = shared_current_z_real + tile_size;

    const int direction_index =
        blockIdx.x * blockDim.x + threadIdx.x;
    const bool active = direction_index < direction_count;
    const double dx = active ? direction_x[direction_index] : 0.0;
    const double dy = active ? direction_y[direction_index] : 0.0;
    const double dz = active ? direction_z[direction_index] : 0.0;
    double sum_x_real = 0.0;
    double sum_x_imag = 0.0;
    double sum_y_real = 0.0;
    double sum_y_imag = 0.0;
    double sum_z_real = 0.0;
    double sum_z_imag = 0.0;

    for (int tile_start = 0;
            tile_start < source_count;
            tile_start += tile_size) {
        const int source_index = tile_start + lane;
        if (source_index < source_count) {
            shared_point_x[lane] = point_x[source_index];
            shared_point_y[lane] = point_y[source_index];
            shared_point_z[lane] = point_z[source_index];
            shared_current_x_real[lane] =
                current_x_real[source_index];
            shared_current_x_imag[lane] =
                current_x_imag[source_index];
            shared_current_y_real[lane] =
                current_y_real[source_index];
            shared_current_y_imag[lane] =
                current_y_imag[source_index];
            shared_current_z_real[lane] =
                current_z_real[source_index];
            shared_current_z_imag[lane] =
                current_z_imag[source_index];
        }
        __syncthreads();

        if (active) {
            const int remaining = source_count - tile_start;
            const int current_tile_count =
                remaining < tile_size ? remaining : tile_size;
            for (int tile_index = 0;
                    tile_index < current_tile_count;
                    ++tile_index) {
                accumulate_source(
                    dx, dy, dz,
                    shared_point_x[tile_index],
                    shared_point_y[tile_index],
                    shared_point_z[tile_index],
                    shared_current_x_real[tile_index],
                    shared_current_x_imag[tile_index],
                    shared_current_y_real[tile_index],
                    shared_current_y_imag[tile_index],
                    shared_current_z_real[tile_index],
                    shared_current_z_imag[tile_index],
                    wave_number,
                    &sum_x_real, &sum_x_imag,
                    &sum_y_real, &sum_y_imag,
                    &sum_z_real, &sum_z_imag);
            }
        }
        __syncthreads();
    }

    if (active) {
        write_transverse_field(
            direction_index, dx, dy, dz,
            sum_x_real, sum_x_imag,
            sum_y_real, sum_y_imag,
            sum_z_real, sum_z_imag,
            common_factor_real, common_factor_imag,
            field_x_real, field_x_imag,
            field_y_real, field_y_imag,
            field_z_real, field_z_imag);
    }
}
