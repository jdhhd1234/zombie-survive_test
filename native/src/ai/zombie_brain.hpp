#pragma once

#include "combat_data.hpp"
#include "crowd_data.hpp"

// 좀비: 병사를 보거나 총소리를 들으면 쫓아가서 문다. 총에 맞으면 잠깐 느려진다.
class ZombieBrain
{
public:
    void update(CrowdData& crowd, const CombatScratch& scratch, float delta);

private:
    void chase(CrowdData& crowd, std::size_t zombie, int target, float speed);
    void bite(CrowdData& crowd, std::size_t zombie, int target);
};
