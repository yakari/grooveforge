// ymfm_unity.h — ymfm's sources, built inside gf_chip_fm.cpp.
//
// Marked as a system header so the compiler keeps ymfm's own warnings
// (unused parameters, sign comparisons) out of GrooveForge's build output,
// including those its templates raise where gf_chip_fm.cpp instantiates them.

#ifndef GF_YMFM_UNITY_H
#define GF_YMFM_UNITY_H

#if defined(__GNUC__) || defined(__clang__)
#pragma GCC system_header
#elif defined(_MSC_VER)
#pragma warning(push, 0)
#endif

#include "ymfm/ymfm_opn.cpp"
#include "ymfm/ymfm_opl.cpp"
#include "ymfm/ymfm_adpcm.cpp"
#include "ymfm/ymfm_ssg.cpp"
#include "ymfm/ymfm_pcm.cpp"

#if defined(_MSC_VER)
#pragma warning(pop)
#endif

#endif // GF_YMFM_UNITY_H
