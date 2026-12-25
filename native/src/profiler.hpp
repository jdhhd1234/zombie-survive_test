#pragma once

#include "profile_data.hpp"

#include <array>
#include <cstdint>

// 개발용 시간 측정기. 꺼져 있으면(기본) 시계를 읽지 않는다. 읽는 쪽은 tools/perf.py다.
class Profiler
{
public:
    void setEnabled(bool on);
    void reset();
    // 구간을 시작할 때 부르고, 돌려받은 값을 stop에 넘긴다.
    double start() const;
    void stop(int section, double started);
    void tally(int kind, std::int64_t amount);
    double getMilliseconds(int section) const;
    std::int64_t getTally(int kind) const;

private:
    bool enabled = false;
    std::array<double, PROFILE_COUNT> spent{};
    std::array<std::int64_t, TALLY_COUNT> tallies{};
};
