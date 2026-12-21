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
    template <typename T>
    void moveLastTo(std::vector<T>& values, std::size_t index)
    {
        values[index] = values.back();
        values.pop_back();
    }
};
