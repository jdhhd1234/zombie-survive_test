#include "profiler.hpp"

#include <chrono>

void Profiler::setEnabled(bool on)
{
    enabled = on;
    reset();
}

void Profiler::reset()
{
    spent.fill(0.0);
    tallies.fill(0);
}

double Profiler::start() const
{
    if (!enabled)
    {
        return 0.0;
    }
    const std::chrono::duration<double, std::milli> now = std::chrono::steady_clock::now().time_since_epoch();
    return now.count();
}

void Profiler::stop(int section, double started)
{
    if (enabled)
    {
        spent[static_cast<std::size_t>(section)] += start() - started;
    }
}

void Profiler::tally(int kind, std::int64_t amount)
{
    if (enabled)
    {
        tallies[static_cast<std::size_t>(kind)] += amount;
    }
}

double Profiler::getMilliseconds(int section) const
{
    return spent[static_cast<std::size_t>(section)];
}

std::int64_t Profiler::getTally(int kind) const
{
    return tallies[static_cast<std::size_t>(kind)];
}
