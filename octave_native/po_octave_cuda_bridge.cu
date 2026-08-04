#include <cuda_runtime.h>
#include <cuComplex.h>

#include <cstdint>
#include <cstdio>
#include <cstring>
#include <vector>

#include <cufinufft.h>

#if defined(_WIN32)
#include <windows.h>
#endif

#include "../cuda/po_green_kernels.cu"
#include "../cuda/po_farfield_kernels.cu"
#include "../cuda/ptd_shore_yaghjian_kernels.cu"

#if defined(_WIN32)
#define PO_EXPORT extern "C" __declspec(dllexport)
#else
#define PO_EXPORT extern "C"
#endif

namespace {

thread_local char last_error_message[2048] = "";

using CufinufftDefaultOptions = void (*)(cufinufft_opts *);
using CufinufftMakePlan = int (*)(
    int,
    int,
    const int64_t *,
    int,
    int,
    double,
    cufinufft_plan *,
    cufinufft_opts *);
using CufinufftSetPoints = int (*)(
    cufinufft_plan,
    int64_t,
    double *,
    double *,
    double *,
    int,
    double *,
    double *,
    double *);
using CufinufftExecute = int (*)(
    cufinufft_plan,
    cuDoubleComplex *,
    cuDoubleComplex *);
using CufinufftDestroy = int (*)(cufinufft_plan);

struct CufinufftApi {
#if defined(_WIN32)
    HMODULE library = nullptr;
#else
    void *library = nullptr;
#endif
    CufinufftDefaultOptions default_options = nullptr;
    CufinufftMakePlan make_plan = nullptr;
    CufinufftSetPoints set_points = nullptr;
    CufinufftExecute execute = nullptr;
    CufinufftDestroy destroy = nullptr;
};

CufinufftApi cufinufft_api;

void clear_last_error()
{
    last_error_message[0] = '\0';
}

void set_last_error(const char *stage, const char *detail)
{
    std::snprintf(
        last_error_message,
        sizeof(last_error_message),
        "%s: %s",
        stage,
        detail != nullptr ? detail : "unknown error");
}

void set_cuda_error(const char *stage, cudaError_t status)
{
    set_last_error(stage, cudaGetErrorString(status));
}

void set_finufft_error(const char *stage, int status)
{
    char detail[96];
    std::snprintf(detail, sizeof(detail), "cuFINUFFT error code %d", status);
    set_last_error(stage, detail);
}

bool load_cufinufft()
{
    if (cufinufft_api.library != nullptr) {
        return true;
    }
#if defined(_WIN32)
    HMODULE this_module = nullptr;
    if (!GetModuleHandleExA(
            GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS |
                GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
            reinterpret_cast<LPCSTR>(&load_cufinufft),
            &this_module)) {
        set_last_error(
            "load cufinufft.dll",
            "could not locate the CUDA bridge module");
        return false;
    }
    char module_path[MAX_PATH];
    const DWORD length =
        GetModuleFileNameA(this_module, module_path, MAX_PATH);
    if (length == 0 || length >= MAX_PATH) {
        set_last_error(
            "load cufinufft.dll",
            "could not read the CUDA bridge path");
        return false;
    }
    char *last_separator = std::strrchr(module_path, '\\');
    if (last_separator == nullptr) {
        set_last_error(
            "load cufinufft.dll",
            "CUDA bridge path has no directory");
        return false;
    }
    *(last_separator + 1) = '\0';
    std::strncat(
        module_path,
        "cufinufft.dll",
        MAX_PATH - std::strlen(module_path) - 1);
    cufinufft_api.library = LoadLibraryA(module_path);
    if (cufinufft_api.library == nullptr) {
        set_last_error(
            "load cufinufft.dll",
            "the library or one of its CUDA dependencies is unavailable");
        return false;
    }
    auto symbol = [](const char *name) -> void * {
        return reinterpret_cast<void *>(
            GetProcAddress(cufinufft_api.library, name));
    };
#else
    set_last_error(
        "load cufinufft",
        "this bridge build currently supports Windows only");
    return false;
#endif
    cufinufft_api.default_options =
        reinterpret_cast<CufinufftDefaultOptions>(
            symbol("cufinufft_default_opts"));
    cufinufft_api.make_plan = reinterpret_cast<CufinufftMakePlan>(
        symbol("cufinufft_makeplan"));
    cufinufft_api.set_points = reinterpret_cast<CufinufftSetPoints>(
        symbol("cufinufft_setpts"));
    cufinufft_api.execute = reinterpret_cast<CufinufftExecute>(
        symbol("cufinufft_execute"));
    cufinufft_api.destroy = reinterpret_cast<CufinufftDestroy>(
        symbol("cufinufft_destroy"));
    if (cufinufft_api.default_options == nullptr ||
        cufinufft_api.make_plan == nullptr ||
        cufinufft_api.set_points == nullptr ||
        cufinufft_api.execute == nullptr ||
        cufinufft_api.destroy == nullptr) {
        set_last_error(
            "load cufinufft.dll",
            "the required Double-Precision C exports are missing");
        return false;
    }
    return true;
}

template <typename T>
class DeviceBuffer {
public:
    DeviceBuffer() : pointer_(nullptr) {}

    ~DeviceBuffer()
    {
        if (pointer_ != nullptr) {
            cudaFree(pointer_);
        }
    }

    bool allocate(std::size_t count, const char *stage)
    {
        const cudaError_t status =
            cudaMalloc(reinterpret_cast<void **>(&pointer_), count * sizeof(T));
        if (status != cudaSuccess) {
            set_cuda_error(stage, status);
            return false;
        }
        return true;
    }

    bool copy_from_host(
        const T *source,
        std::size_t count,
        const char *stage)
    {
        const cudaError_t status = cudaMemcpy(
            pointer_,
            source,
            count * sizeof(T),
            cudaMemcpyHostToDevice);
        if (status != cudaSuccess) {
            set_cuda_error(stage, status);
            return false;
        }
        return true;
    }

    bool copy_to_host(
        T *destination,
        std::size_t count,
        const char *stage) const
    {
        const cudaError_t status = cudaMemcpy(
            destination,
            pointer_,
            count * sizeof(T),
            cudaMemcpyDeviceToHost);
        if (status != cudaSuccess) {
            set_cuda_error(stage, status);
            return false;
        }
        return true;
    }

    T *get() { return pointer_; }
    const T *get() const { return pointer_; }

private:
    T *pointer_;
};

bool initialize_cuda()
{
    const cudaError_t status = cudaSetDevice(0);
    if (status != cudaSuccess) {
        set_cuda_error("cudaSetDevice", status);
        return false;
    }
    return true;
}

} // namespace

PO_EXPORT const char *po_cuda_last_error()
{
    return last_error_message;
}

PO_EXPORT int po_green_cuda_f64(
    const double *observation_points,
    int observation_count,
    const double *source_points,
    int source_count,
    const double *weighted_current_real,
    const double *weighted_current_imag,
    double wave_number,
    double *field_real,
    double *field_imag)
{
    clear_last_error();
    if (observation_points == nullptr || source_points == nullptr ||
        weighted_current_real == nullptr ||
        weighted_current_imag == nullptr ||
        field_real == nullptr || field_imag == nullptr ||
        observation_count < 1 || source_count < 1) {
        set_last_error("po_green_cuda_f64", "invalid input pointer or size");
        return 1;
    }
    if (!initialize_cuda()) {
        return 2;
    }

    const std::size_t observation_values =
        static_cast<std::size_t>(observation_count) * 3;
    const std::size_t source_values =
        static_cast<std::size_t>(source_count) * 3;

    DeviceBuffer<double> device_observations;
    DeviceBuffer<double> device_sources;
    DeviceBuffer<double> device_current_real;
    DeviceBuffer<double> device_current_imag;
    DeviceBuffer<double> device_field_real;
    DeviceBuffer<double> device_field_imag;

    if (!device_observations.allocate(
            observation_values, "allocate observation points") ||
        !device_sources.allocate(source_values, "allocate source points") ||
        !device_current_real.allocate(
            source_values, "allocate real source currents") ||
        !device_current_imag.allocate(
            source_values, "allocate imaginary source currents") ||
        !device_field_real.allocate(
            observation_values, "allocate real output field") ||
        !device_field_imag.allocate(
            observation_values, "allocate imaginary output field")) {
        return 4;
    }

    if (!device_observations.copy_from_host(
            observation_points,
            observation_values,
            "copy observation points") ||
        !device_sources.copy_from_host(
            source_points,
            source_values,
            "copy source points") ||
        !device_current_real.copy_from_host(
            weighted_current_real,
            source_values,
            "copy real source currents") ||
        !device_current_imag.copy_from_host(
            weighted_current_imag,
            source_values,
            "copy imaginary source currents")) {
        return 5;
    }

    const int thread_count = 64;
    const int block_count =
        (observation_count + thread_count - 1) / thread_count;
    po_green_direct_f64<<<block_count, thread_count>>>(
        device_observations.get(),
        device_observations.get() + observation_count,
        device_observations.get() + 2 * observation_count,
        device_sources.get(),
        device_sources.get() + source_count,
        device_sources.get() + 2 * source_count,
        device_current_real.get(),
        device_current_imag.get(),
        device_current_real.get() + source_count,
        device_current_imag.get() + source_count,
        device_current_real.get() + 2 * source_count,
        device_current_imag.get() + 2 * source_count,
        wave_number,
        source_count,
        observation_count,
        device_field_real.get(),
        device_field_imag.get(),
        device_field_real.get() + observation_count,
        device_field_imag.get() + observation_count,
        device_field_real.get() + 2 * observation_count,
        device_field_imag.get() + 2 * observation_count);

    cudaError_t cuda_status = cudaGetLastError();
    if (cuda_status != cudaSuccess) {
        set_cuda_error("launch po_green_direct_f64", cuda_status);
        return 5;
    }
    cuda_status = cudaDeviceSynchronize();
    if (cuda_status != cudaSuccess) {
        set_cuda_error("synchronize po_green_direct_f64", cuda_status);
        return 6;
    }

    if (!device_field_real.copy_to_host(
            field_real, observation_values, "copy real Green field") ||
        !device_field_imag.copy_to_host(
            field_imag, observation_values, "copy imaginary Green field")) {
        return 7;
    }
    return 0;
}

PO_EXPORT int po_green_cuda_mixed_f64(
    const double *observation_points,
    int observation_count,
    const double *source_points,
    int source_count,
    const double *weighted_current_real,
    const double *weighted_current_imag,
    double wave_number,
    double *field_real,
    double *field_imag)
{
    clear_last_error();
    if (observation_points == nullptr || source_points == nullptr ||
        weighted_current_real == nullptr ||
        weighted_current_imag == nullptr ||
        field_real == nullptr || field_imag == nullptr ||
        observation_count < 1 || source_count < 1) {
        set_last_error(
            "po_green_cuda_mixed_f64", "invalid input pointer or size");
        return 1;
    }
    if (!initialize_cuda()) {
        return 2;
    }

    const std::size_t observation_values =
        static_cast<std::size_t>(observation_count) * 3;
    const std::size_t source_values =
        static_cast<std::size_t>(source_count) * 3;

    DeviceBuffer<double> device_observations;
    DeviceBuffer<double> device_sources;
    DeviceBuffer<double> device_current_real;
    DeviceBuffer<double> device_current_imag;
    DeviceBuffer<double> device_field_real;
    DeviceBuffer<double> device_field_imag;

    if (!device_observations.allocate(
            observation_values, "allocate mixed observation points") ||
        !device_sources.allocate(
            source_values, "allocate mixed source points") ||
        !device_current_real.allocate(
            source_values, "allocate real mixed source currents") ||
        !device_current_imag.allocate(
            source_values, "allocate imaginary mixed source currents") ||
        !device_field_real.allocate(
            observation_values, "allocate real mixed output field") ||
        !device_field_imag.allocate(
            observation_values, "allocate imaginary mixed output field")) {
        return 4;
    }

    if (!device_observations.copy_from_host(
            observation_points,
            observation_values,
            "copy mixed observation points") ||
        !device_sources.copy_from_host(
            source_points,
            source_values,
            "copy mixed source points") ||
        !device_current_real.copy_from_host(
            weighted_current_real,
            source_values,
            "copy real mixed source currents") ||
        !device_current_imag.copy_from_host(
            weighted_current_imag,
            source_values,
            "copy imaginary mixed source currents")) {
        return 5;
    }

    const int thread_count = 64;
    const int block_count =
        (observation_count + thread_count - 1) / thread_count;
    po_green_mixed_tiles_f64<<<block_count, thread_count>>>(
        device_observations.get(),
        device_observations.get() + observation_count,
        device_observations.get() + 2 * observation_count,
        device_sources.get(),
        device_sources.get() + source_count,
        device_sources.get() + 2 * source_count,
        device_current_real.get(),
        device_current_imag.get(),
        device_current_real.get() + source_count,
        device_current_imag.get() + source_count,
        device_current_real.get() + 2 * source_count,
        device_current_imag.get() + 2 * source_count,
        wave_number,
        source_count,
        observation_count,
        device_field_real.get(),
        device_field_imag.get(),
        device_field_real.get() + observation_count,
        device_field_imag.get() + observation_count,
        device_field_real.get() + 2 * observation_count,
        device_field_imag.get() + 2 * observation_count);

    cudaError_t cuda_status = cudaGetLastError();
    if (cuda_status != cudaSuccess) {
        set_cuda_error("launch po_green_mixed_tiles_f64", cuda_status);
        return 5;
    }
    cuda_status = cudaDeviceSynchronize();
    if (cuda_status != cudaSuccess) {
        set_cuda_error(
            "synchronize po_green_mixed_tiles_f64", cuda_status);
        return 6;
    }

    if (!device_field_real.copy_to_host(
            field_real, observation_values, "copy real mixed Green field") ||
        !device_field_imag.copy_to_host(
            field_imag,
            observation_values,
            "copy imaginary mixed Green field")) {
        return 7;
    }
    return 0;
}

PO_EXPORT int po_farfield_cuda_f64(
    const double *directions,
    int direction_count,
    const double *source_points,
    int source_count,
    const double *weighted_current_real,
    const double *weighted_current_imag,
    double wave_number,
    double common_factor_real,
    double common_factor_imag,
    double *field_real,
    double *field_imag)
{
    clear_last_error();
    if (directions == nullptr || source_points == nullptr ||
        weighted_current_real == nullptr ||
        weighted_current_imag == nullptr ||
        field_real == nullptr || field_imag == nullptr ||
        direction_count < 1 || source_count < 1) {
        set_last_error(
            "po_farfield_cuda_f64", "invalid input pointer or size");
        return 1;
    }
    if (!initialize_cuda()) {
        return 2;
    }

    const std::size_t direction_values =
        static_cast<std::size_t>(direction_count) * 3;
    const std::size_t source_values =
        static_cast<std::size_t>(source_count) * 3;

    DeviceBuffer<double> device_directions;
    DeviceBuffer<double> device_sources;
    DeviceBuffer<double> device_current_real;
    DeviceBuffer<double> device_current_imag;
    DeviceBuffer<double> device_field_real;
    DeviceBuffer<double> device_field_imag;

    if (!device_directions.allocate(
            direction_values, "allocate far-field directions") ||
        !device_sources.allocate(
            source_values, "allocate far-field source points") ||
        !device_current_real.allocate(
            source_values, "allocate real far-field currents") ||
        !device_current_imag.allocate(
            source_values, "allocate imaginary far-field currents") ||
        !device_field_real.allocate(
            direction_values, "allocate real far-field output") ||
        !device_field_imag.allocate(
            direction_values, "allocate imaginary far-field output")) {
        return 3;
    }

    if (!device_directions.copy_from_host(
            directions, direction_values, "copy far-field directions") ||
        !device_sources.copy_from_host(
            source_points, source_values, "copy far-field source points") ||
        !device_current_real.copy_from_host(
            weighted_current_real,
            source_values,
            "copy real far-field currents") ||
        !device_current_imag.copy_from_host(
            weighted_current_imag,
            source_values,
            "copy imaginary far-field currents")) {
        return 4;
    }

    const int thread_count = 64;
    const int block_count =
        (direction_count + thread_count - 1) / thread_count;
    po_farfield_direct_f64<<<block_count, thread_count>>>(
        device_directions.get(),
        device_directions.get() + direction_count,
        device_directions.get() + 2 * direction_count,
        device_sources.get(),
        device_sources.get() + source_count,
        device_sources.get() + 2 * source_count,
        device_current_real.get(),
        device_current_imag.get(),
        device_current_real.get() + source_count,
        device_current_imag.get() + source_count,
        device_current_real.get() + 2 * source_count,
        device_current_imag.get() + 2 * source_count,
        wave_number,
        common_factor_real,
        common_factor_imag,
        source_count,
        direction_count,
        device_field_real.get(),
        device_field_imag.get(),
        device_field_real.get() + direction_count,
        device_field_imag.get() + direction_count,
        device_field_real.get() + 2 * direction_count,
        device_field_imag.get() + 2 * direction_count);

    cudaError_t cuda_status = cudaGetLastError();
    if (cuda_status != cudaSuccess) {
        set_cuda_error("launch po_farfield_direct_f64", cuda_status);
        return 5;
    }
    cuda_status = cudaDeviceSynchronize();
    if (cuda_status != cudaSuccess) {
        set_cuda_error("synchronize po_farfield_direct_f64", cuda_status);
        return 6;
    }

    if (!device_field_real.copy_to_host(
            field_real, direction_values, "copy real far-field output") ||
        !device_field_imag.copy_to_host(
            field_imag,
            direction_values,
            "copy imaginary far-field output")) {
        return 7;
    }
    return 0;
}

PO_EXPORT int po_ptd_cuda_f64(
    const double *targets,
    int target_count,
    const double *source_data,
    int source_count,
    const double *tm_strength_real,
    const double *tm_strength_imag,
    const double *te_strength_real,
    const double *te_strength_imag,
    double wave_number,
    double free_space_impedance,
    double observation_radius,
    double denominator_floor,
    int far_mode,
    int project_alpha_branch,
    int far_source_phase_sign,
    int te_phi_sign,
    int te_theta_sign,
    int calculate_electric,
    int calculate_magnetic,
    double *electric_real,
    double *electric_imag,
    double *magnetic_real,
    double *magnetic_imag)
{
    clear_last_error();
    if (targets == nullptr || source_data == nullptr ||
        tm_strength_real == nullptr || tm_strength_imag == nullptr ||
        te_strength_real == nullptr || te_strength_imag == nullptr ||
        electric_real == nullptr || electric_imag == nullptr ||
        magnetic_real == nullptr || magnetic_imag == nullptr ||
        target_count < 1 || source_count < 1 ||
        (!calculate_electric && !calculate_magnetic)) {
        set_last_error(
            "po_ptd_cuda_f64", "invalid input pointer, size, or field flags");
        return 1;
    }
    if (!initialize_cuda()) {
        return 2;
    }

    const std::size_t target_values =
        static_cast<std::size_t>(target_count) * 3;
    const std::size_t source_values =
        static_cast<std::size_t>(source_count) * 19;
    const std::size_t output_values =
        static_cast<std::size_t>(target_count) * 3;

    DeviceBuffer<double> device_targets;
    DeviceBuffer<double> device_sources;
    DeviceBuffer<double> device_tm_real;
    DeviceBuffer<double> device_tm_imag;
    DeviceBuffer<double> device_te_real;
    DeviceBuffer<double> device_te_imag;
    DeviceBuffer<double> device_electric_real;
    DeviceBuffer<double> device_electric_imag;
    DeviceBuffer<double> device_magnetic_real;
    DeviceBuffer<double> device_magnetic_imag;

    if (!device_targets.allocate(target_values, "allocate PTD targets") ||
        !device_sources.allocate(source_values, "allocate PTD sources") ||
        !device_tm_real.allocate(source_count, "allocate PTD TM real") ||
        !device_tm_imag.allocate(source_count, "allocate PTD TM imaginary") ||
        !device_te_real.allocate(source_count, "allocate PTD TE real") ||
        !device_te_imag.allocate(source_count, "allocate PTD TE imaginary") ||
        !device_electric_real.allocate(
            output_values, "allocate PTD electric real") ||
        !device_electric_imag.allocate(
            output_values, "allocate PTD electric imaginary") ||
        !device_magnetic_real.allocate(
            output_values, "allocate PTD magnetic real") ||
        !device_magnetic_imag.allocate(
            output_values, "allocate PTD magnetic imaginary")) {
        return 3;
    }

    if (!device_targets.copy_from_host(
            targets, target_values, "copy PTD targets") ||
        !device_sources.copy_from_host(
            source_data, source_values, "copy PTD sources") ||
        !device_tm_real.copy_from_host(
            tm_strength_real, source_count, "copy PTD TM real") ||
        !device_tm_imag.copy_from_host(
            tm_strength_imag, source_count, "copy PTD TM imaginary") ||
        !device_te_real.copy_from_host(
            te_strength_real, source_count, "copy PTD TE real") ||
        !device_te_imag.copy_from_host(
            te_strength_imag, source_count, "copy PTD TE imaginary")) {
        return 4;
    }

    const int thread_count = 64;
    const int block_count =
        (target_count + thread_count - 1) / thread_count;
    ptd_shore_yaghjian_f64<<<block_count, thread_count>>>(
        device_targets.get(),
        device_targets.get() + target_count,
        device_targets.get() + 2 * target_count,
        device_sources.get(),
        device_tm_real.get(),
        device_tm_imag.get(),
        device_te_real.get(),
        device_te_imag.get(),
        wave_number,
        free_space_impedance,
        observation_radius,
        denominator_floor,
        far_mode,
        project_alpha_branch,
        far_source_phase_sign,
        te_phi_sign,
        te_theta_sign,
        calculate_electric,
        calculate_magnetic,
        source_count,
        target_count,
        device_electric_real.get(),
        device_electric_imag.get(),
        device_electric_real.get() + target_count,
        device_electric_imag.get() + target_count,
        device_electric_real.get() + 2 * target_count,
        device_electric_imag.get() + 2 * target_count,
        device_magnetic_real.get(),
        device_magnetic_imag.get(),
        device_magnetic_real.get() + target_count,
        device_magnetic_imag.get() + target_count,
        device_magnetic_real.get() + 2 * target_count,
        device_magnetic_imag.get() + 2 * target_count);

    cudaError_t cuda_status = cudaGetLastError();
    if (cuda_status != cudaSuccess) {
        set_cuda_error("launch ptd_shore_yaghjian_f64", cuda_status);
        return 5;
    }
    cuda_status = cudaDeviceSynchronize();
    if (cuda_status != cudaSuccess) {
        set_cuda_error("synchronize ptd_shore_yaghjian_f64", cuda_status);
        return 6;
    }

    if (calculate_electric &&
        (!device_electric_real.copy_to_host(
            electric_real, output_values, "copy PTD electric real") ||
         !device_electric_imag.copy_to_host(
            electric_imag, output_values, "copy PTD electric imaginary"))) {
        return 7;
    }
    if (calculate_magnetic &&
        (!device_magnetic_real.copy_to_host(
            magnetic_real, output_values, "copy PTD magnetic real") ||
         !device_magnetic_imag.copy_to_host(
            magnetic_imag, output_values, "copy PTD magnetic imaginary"))) {
        return 8;
    }
    return 0;
}
PO_EXPORT int po_nufft3d_type3_cuda_f64(
    const double *source_points,
    int64_t source_count,
    const double *weighted_current_real,
    const double *weighted_current_imag,
    const double *target_frequencies,
    int target_count,
    double tolerance,
    double upsampling_factor,
    double *field_real,
    double *field_imag)
{
    clear_last_error();
    if (source_points == nullptr || weighted_current_real == nullptr ||
        weighted_current_imag == nullptr ||
        target_frequencies == nullptr ||
        field_real == nullptr || field_imag == nullptr ||
        source_count < 1 || target_count < 1) {
        set_last_error(
            "po_nufft3d_type3_cuda_f64",
            "invalid input pointer or size");
        return 1;
    }
    if (!initialize_cuda()) {
        return 2;
    }
    if (!load_cufinufft()) {
        return 3;
    }

    const std::size_t source_values =
        static_cast<std::size_t>(source_count) * 3;
    const std::size_t target_values =
        static_cast<std::size_t>(target_count) * 3;

    DeviceBuffer<double> device_sources;
    DeviceBuffer<double> device_targets;
    DeviceBuffer<cuDoubleComplex> device_strengths;
    DeviceBuffer<cuDoubleComplex> device_output;

    if (!device_sources.allocate(source_values, "allocate NUFFT sources") ||
        !device_targets.allocate(target_values, "allocate NUFFT targets") ||
        !device_strengths.allocate(
            static_cast<std::size_t>(source_count),
            "allocate NUFFT strengths") ||
        !device_output.allocate(
            static_cast<std::size_t>(target_count),
            "allocate NUFFT output")) {
        return 3;
    }
    if (!device_sources.copy_from_host(
            source_points, source_values, "copy NUFFT sources") ||
        !device_targets.copy_from_host(
            target_frequencies, target_values, "copy NUFFT targets")) {
        return 4;
    }

    cufinufft_opts options;
    cufinufft_api.default_options(&options);
    options.upsampfac = upsampling_factor;
    options.gpu_maxbatchsize = 1;
    options.debug = 0;

    int64_t mode_counts[3] = {
        static_cast<int64_t>(target_count), 1, 1};
    cufinufft_plan plan = nullptr;
    int finufft_status = cufinufft_api.make_plan(
        3,
        3,
        mode_counts,
        1,
        1,
        tolerance,
        &plan,
        &options);
    if (finufft_status != 0) {
        set_finufft_error("cufinufft_makeplan", finufft_status);
        return 6;
    }

    finufft_status = cufinufft_api.set_points(
        plan,
        source_count,
        device_sources.get(),
        device_sources.get() + source_count,
        device_sources.get() + 2 * source_count,
        target_count,
        device_targets.get(),
        device_targets.get() + target_count,
        device_targets.get() + 2 * target_count);
    if (finufft_status != 0) {
        set_finufft_error("cufinufft_setpts", finufft_status);
        cufinufft_api.destroy(plan);
        return 7;
    }

    std::vector<cuDoubleComplex> host_strengths(
        static_cast<std::size_t>(source_count));
    std::vector<cuDoubleComplex> host_output(
        static_cast<std::size_t>(target_count));

    for (int component = 0; component < 3; ++component) {
        const std::size_t source_offset =
            static_cast<std::size_t>(component) *
            static_cast<std::size_t>(source_count);
        const std::size_t target_offset =
            static_cast<std::size_t>(component) *
            static_cast<std::size_t>(target_count);
        for (int64_t source_index = 0;
                source_index < source_count;
                ++source_index) {
            const std::size_t index =
                source_offset + static_cast<std::size_t>(source_index);
            host_strengths[static_cast<std::size_t>(source_index)] =
                make_cuDoubleComplex(
                    weighted_current_real[index],
                    weighted_current_imag[index]);
        }
        if (!device_strengths.copy_from_host(
                host_strengths.data(),
                static_cast<std::size_t>(source_count),
                "copy NUFFT strengths")) {
            cufinufft_api.destroy(plan);
            return 8;
        }

        finufft_status = cufinufft_api.execute(
            plan, device_strengths.get(), device_output.get());
        if (finufft_status != 0) {
            set_finufft_error("cufinufft_execute", finufft_status);
            cufinufft_api.destroy(plan);
            return 9;
        }
        const cudaError_t synchronize_status = cudaDeviceSynchronize();
        if (synchronize_status != cudaSuccess) {
            set_cuda_error(
                "synchronize cufinufft_execute", synchronize_status);
            cufinufft_api.destroy(plan);
            return 10;
        }
        if (!device_output.copy_to_host(
                host_output.data(),
                static_cast<std::size_t>(target_count),
                "copy NUFFT output")) {
            cufinufft_api.destroy(plan);
            return 11;
        }
        for (int target_index = 0;
                target_index < target_count;
                ++target_index) {
            const cuDoubleComplex value =
                host_output[static_cast<std::size_t>(target_index)];
            field_real[target_offset +
                static_cast<std::size_t>(target_index)] = cuCreal(value);
            field_imag[target_offset +
                static_cast<std::size_t>(target_index)] = cuCimag(value);
        }
    }

    finufft_status = cufinufft_api.destroy(plan);
    if (finufft_status != 0) {
        set_finufft_error("cufinufft_destroy", finufft_status);
        return 12;
    }
    return 0;
}
