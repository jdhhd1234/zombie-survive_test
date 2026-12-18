#include "agent_store.hpp"
#include "combat_tuning.hpp"
#include "crowd_data.hpp"
#include "tactics_data.hpp"

void AgentStore::push(AgentData& agent, int kind, std::uint32_t uid)
{
    agent.uid.push_back(uid);
    if (kind == UNIT_KIND_ZOMBIE)
    {
        agent.hp.push_back(ZOMBIE_HP);
    }
    else
    {
        agent.hp.push_back(SOLDIER_HP);
    }
    agent.cooldown.push_back(0.0f);
    agent.reload.push_back(0.0f);
    agent.rounds.push_back(MAGAZINE_SIZE);
    agent.stagger.push_back(0.0f);
    agent.aggro.push_back(0);

    agent.state.push_back(SOLDIER_IN_POSITION);
    agent.role.push_back(ROLE_FOLLOW);
    agent.rank.push_back(0);
    agent.team.push_back(NO_TEAM);
    agent.actTime.push_back(0.0f);
    agent.alertTime.push_back(0.0f);
    agent.radioTime.push_back(0.0f);
    agent.helpUid.push_back(NO_UID);
    agent.treatTime.push_back(0.0f);
    agent.coverIndex.push_back(-1);
    agent.coverRetry.push_back(0.0f);
    agent.reaction.push_back(REACTION_MIN + (REACTION_MAX - REACTION_MIN) * hashUnit(uid, 1u));
    agent.discipline.push_back(DISCIPLINE_MIN + (DISCIPLINE_MAX - DISCIPLINE_MIN) * hashUnit(uid, 2u));
    agent.despair.push_back(0.0f);
    agent.broken.push_back(0);

    pushSlots(agent.memUid, MEMORY_SLOTS, NO_UID);
    pushSlots(agent.memX, MEMORY_SLOTS, 0.0f);
    pushSlots(agent.memZ, MEMORY_SLOTS, 0.0f);
    pushSlots(agent.memSince, MEMORY_SLOTS, 0.0f);
    pushSlots(agent.memKnown, MEMORY_SLOTS, 0.0f);
    pushSlots(agent.memReport, MEMORY_SLOTS, 0.0f);
    pushSlots(agent.memVisible, MEMORY_SLOTS, std::uint8_t{ 0 });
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
    moveLastTo(agent.role, index);
    moveLastTo(agent.rank, index);
    moveLastTo(agent.team, index);
    moveLastTo(agent.actTime, index);
    moveLastTo(agent.alertTime, index);
    moveLastTo(agent.radioTime, index);
    moveLastTo(agent.helpUid, index);
    moveLastTo(agent.treatTime, index);
    moveLastTo(agent.coverIndex, index);
    moveLastTo(agent.coverRetry, index);
    moveLastTo(agent.reaction, index);
    moveLastTo(agent.discipline, index);
    moveLastTo(agent.despair, index);
    moveLastTo(agent.broken, index);

    moveLastSlots(agent.memUid, index, MEMORY_SLOTS);
    moveLastSlots(agent.memX, index, MEMORY_SLOTS);
    moveLastSlots(agent.memZ, index, MEMORY_SLOTS);
    moveLastSlots(agent.memSince, index, MEMORY_SLOTS);
    moveLastSlots(agent.memKnown, index, MEMORY_SLOTS);
    moveLastSlots(agent.memReport, index, MEMORY_SLOTS);
    moveLastSlots(agent.memVisible, index, MEMORY_SLOTS);
}

float AgentStore::hashUnit(std::uint32_t uid, std::uint32_t salt) const
{
    std::uint32_t h = uid * 2654435761u ^ salt * 2246822519u;
    h ^= h >> 15;
    h *= 2246822519u;
    h ^= h >> 13;
    return static_cast<float>(h & 0xFFFFu) / 65535.0f;
}
