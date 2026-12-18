#pragma once

#include "combat_data.hpp"
#include "tactics_data.hpp"

// 분대 접촉 공유. 병사의 보고는 무전 지연 뒤에 분대 접촉이 된다.
// 같은 좀비의 새 관측은 대기 중인 보고를 고치고, 방금 보고한 위치의 반복은 보내지 않는다.
class SquadRadio
{
public:
    // 끄면 보고가 분대에 닿지 않는다. 분대 공유의 효과를 비교할 때 쓴다.
    void setEnabled(bool value);
    bool isEnabled() const;
    void report(SquadState& squad, std::uint32_t uid, float x, float z);
    void update(std::vector<SquadState>& squads, const CombatScratch& scratch, float delta);
    // 지원 요청: caller가 아는 접촉을 가까운 다른 소대에 알린다. 보고와 같이 무전 지연 뒤에 닿는다.
    void callSupport(std::vector<SquadState>& squads, const CombatScratch& scratch, std::size_t caller);

private:
    void deliver(SquadState& squad, const PendingReport& report);
    bool isGone(const CombatScratch& scratch, std::uint32_t uid) const;

    bool enabled = true;
};
