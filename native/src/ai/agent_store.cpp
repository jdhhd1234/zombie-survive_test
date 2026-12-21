#include "agent_store.hpp"
#include "combat_tuning.hpp"
#include "crowd_data.hpp"

void AgentStore::push(AgentData& agent, int kind, std::uint32_t uid)
{
    agent.uid.push_back(uid);
    float hp = SOLDIER_HP;
    if (kind == UNIT_KIND_ZOMBIE)
    {
        hp = ZOMBIE_HP;
    }
    agent.hp.push_back(hp);
    agent.cooldown.push_back(0.0f);
    agent.reload.push_back(0.0f);
    agent.rounds.push_back(MAGAZINE_SIZE);
    agent.stagger.push_back(0.0f);
    agent.aggro.push_back(0);
    agent.state.push_back(SOLDIER_ADVANCE);
}

void AgentStore::moveLast(AgentData& agent, std::size_t index)
{
    moveLastTo(agent.uid, index);
    moveLastTo(agent.hp, index);
    moveLastTo(agent.cooldown, index);
    moveLastTo(agent.reload, index);
    moveLastTo(agent.rounds, index);
    moveLastTo(agent.stagger, index);
    moveLastTo(agent.aggro, index);
    moveLastTo(agent.state, index);
}
