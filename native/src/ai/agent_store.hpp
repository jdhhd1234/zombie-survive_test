#pragma once

#include "agent_data.hpp"

// AgentData에 유닛을 넣고 빼는 일. CrowdMover가 유닛 배열을 바꿀 때 함께 부른다.
class AgentStore
{
public:
    void push(AgentData& agent, int kind, std::uint32_t uid);
    // index 자리에 마지막 유닛을 옮기고 마지막을 지운다.
    void moveLast(AgentData& agent, std::size_t index);

private:
    // uid로 정하는 0~1 값. 병사마다 다르지만 같은 병사는 언제나 같다.
    float hashUnit(std::uint32_t uid, std::uint32_t salt) const;

    template <typename T>
    void pushSlots(std::vector<T>& values, int slots, T value)
    {
        values.insert(values.end(), static_cast<std::size_t>(slots), value);
    }

    template <typename T>
    void moveLastTo(std::vector<T>& values, std::size_t index)
    {
        values[index] = values.back();
        values.pop_back();
    }

    template <typename T>
    void moveLastSlots(std::vector<T>& values, std::size_t index, int slots)
    {
        const std::size_t width = static_cast<std::size_t>(slots);
        const std::size_t last = values.size() - width;
        for (std::size_t k = 0; k < width; ++k)
        {
            values[index * width + k] = values[last + k];
        }
        values.resize(last);
    }
};
