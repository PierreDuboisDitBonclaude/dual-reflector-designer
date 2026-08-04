#pragma once

#include <cstdint>
#include <stdexcept>
#include <string>

#ifdef _WIN32
#include <windows.h>
#include <finufft_opts.h>

namespace drd_finufft_runtime {

using Plan = void*;
using DefaultOptions = void(__cdecl*)(finufft_opts*);
using MakePlan = int(__cdecl*)(int, int, const std::int64_t*, int, int,
                              double, Plan*, const finufft_opts*);
using SetPoints = int(__cdecl*)(Plan, std::int64_t, const double*,
                               const double*, const double*, std::int64_t,
                               const double*, const double*, const double*);
using Execute = int(__cdecl*)(Plan, void*, void*);
using Destroy = int(__cdecl*)(Plan);

class Library {
public:
    explicit Library(const std::string& path) : module_(LoadLibraryA(path.c_str())) {
        if (!module_) {
            throw std::runtime_error("Unable to load FINUFFT runtime: " + path);
        }
        default_options = symbol<DefaultOptions>("finufft_default_opts");
        make_plan = symbol<MakePlan>("finufft_makeplan");
        set_points = symbol<SetPoints>("finufft_setpts");
        execute = symbol<Execute>("finufft_execute");
        destroy = symbol<Destroy>("finufft_destroy");
    }

    Library(const Library&) = delete;
    Library& operator=(const Library&) = delete;

    ~Library() {
        if (module_) {
            FreeLibrary(module_);
        }
    }

    DefaultOptions default_options = nullptr;
    MakePlan make_plan = nullptr;
    SetPoints set_points = nullptr;
    Execute execute = nullptr;
    Destroy destroy = nullptr;

private:
    template <typename Function>
    Function symbol(const char* name) {
        FARPROC address = GetProcAddress(module_, name);
        if (!address) {
            throw std::runtime_error(std::string("FINUFFT symbol is missing: ") + name);
        }
        return reinterpret_cast<Function>(address);
    }

    HMODULE module_ = nullptr;
};

class PlanGuard {
public:
    explicit PlanGuard(Destroy destroy) : destroy_(destroy) {}
    PlanGuard(const PlanGuard&) = delete;
    PlanGuard& operator=(const PlanGuard&) = delete;
    ~PlanGuard() {
        if (plan_) {
            destroy_(plan_);
        }
    }

    Plan* address() { return &plan_; }
    Plan get() const { return plan_; }

private:
    Destroy destroy_;
    Plan plan_ = nullptr;
};

inline void check_status(int status, const char* operation) {
    // FINUFFT status 1 is a documented accuracy warning. The transform is
    // still returned at the best accuracy supported by Double Precision.
    if (status > 1) {
        throw std::runtime_error(std::string("FINUFFT ") + operation +
                                 " failed with status " +
                                 std::to_string(status));
    }
}

}  // namespace drd_finufft_runtime

#else
#error "The bundled FINUFFT runtime adapter currently supports Windows only."
#endif
