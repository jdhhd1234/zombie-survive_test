#pragma once

#include "combat_data.hpp"
#include "crowd_data.hpp"
#include "field_orders.hpp"
#include "tactics_data.hpp"

#include <utility>

// 분대 AI. 분대가 공유하는 접촉(병사 보고)만 보고 작전 상태를 정하고 병사에게 역할을 맡긴다.
//   전진: 접촉이 없다. 명령 지점으로 간다.
//   견제: 접촉이 가까워지면 멈춰 횡대로 벌려 서서 화력으로 붙잡는다.
//   측면: 화력조가 자리 잡고 위협이 크면 기동조가 횡대 끝에서 앞으로 꺾어 십자 사격을 만든다.
//   돌격: 남은 좀비가 적으면 다가가서 정리한다.
//   수습: 무너지거나 많이 잃으면 위협 반대쪽으로 물러나 다시 모인다.
// 분대는 병사를 직접 움직이지 않는다. 기준점과 역할만 알리고, 자리 계산과 행동은 병사가 한다.
class SquadTactics
{
public:
    // 끄면 분대는 늘 전진 상태다. 병사는 명령 지점으로 가면서 각자 싸운다.
    void setEnabled(bool value);
    void brief(CrowdData& crowd, std::vector<SquadState>& squads, int group, std::uint8_t order, float x, float z,
        float radius);
    void update(CrowdData& crowd, const GroupData& groups, const CombatScratch& scratch,
        std::vector<SquadState>& squads, float delta);
    // 병사가 지금 서야 할 자리
    void slotOf(const CrowdData& crowd, const SquadState& squad, std::size_t soldier, float& x, float& z) const;

private:
    void survey(const CrowdData& crowd, const CombatScratch& scratch, const SquadState& squad, int group,
        SquadPicture& picture) const;
    void decide(CrowdData& crowd, const GroupData& groups, const CombatScratch& scratch, SquadState& squad,
        int group, const SquadPicture& picture);
    void setOp(CrowdData& crowd, const CombatScratch& scratch, SquadState& squad, int group, std::uint8_t op,
        std::uint8_t role);
    void deployLine(CrowdData& crowd, const GroupData& groups, const CombatScratch& scratch, SquadState& squad,
        int group, const SquadPicture& picture);
    void planFlank(CrowdData& crowd, const CombatScratch& scratch, SquadState& squad, int group,
        const SquadPicture& picture);
    bool flankArrived(const CrowdData& crowd, const CombatScratch& scratch, const SquadState& squad,
        int group) const;
    void pickFocus(SquadState& squad, const SquadPicture& picture) const;
    float angleGap(float a, float b) const;

    bool enabled = true;
    FieldOrders orders;
    std::vector<std::pair<float, int>> candidates;
};
