#pragma once

#include "combat_data.hpp"
#include "crowd_data.hpp"

#include <vector>

// 크게 다친 병사를 가까운 조원이 찾아가 붕대로 치료한다.
// 주변에 보이는 좀비가 없을 때만 치료를 시작하고, 위협이 보이면 그만둔다.
class FieldMedic
{
public:
    // 치료할 조원을 정하고, 이번 단계에 치료받는 병사를 표시한다.
    void update(CrowdData& crowd, const CombatScratch& scratch);
    bool isTreated(std::size_t soldier) const;
    // 치료를 맡은 병사면 true. 가야 할 곳과 붕대를 감는 중인지 알려 준다.
    bool duty(CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier, float delta, float& x, float& z,
        bool& bandaging);

private:
    bool isPatient(const CrowdData& crowd, std::size_t soldier) const;
    bool isSafe(const CrowdData& crowd, std::size_t soldier) const;
    int patientOf(const CrowdData& crowd, const CombatScratch& scratch, std::size_t medic) const;
    void assign(CrowdData& crowd, const CombatScratch& scratch, std::size_t patient);

    std::vector<std::uint8_t> treated;
    std::vector<std::uint8_t> claimed;
};
