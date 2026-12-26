#pragma once

#include "corpse_data.hpp"

#include <vector>

// 래그돌의 움직임(베를레 적분과 막대 구속)과 본 행렬을 계산한다.
class RagdollSolver
{
public:
    void begin(const DollRig& rig, const CorpseSlot& corpse, Ragdoll& doll) const;
    // 깨어 있는 래그돌을 DOLL_STEP만큼 움직인다.
    void step(const DollRig& rig, std::vector<Ragdoll>& dolls, const std::vector<Pusher>& pushers) const;
    // 유닛의 상자가 점에 닿았는지
    bool touches(const Pusher& pusher, const godot::Vector3& point) const;
    // 몸의 부분마다 원래 자세에서 지금 자세로 옮기는 변환
    std::array<godot::Transform3D, PART_COUNT> pose(const DollRig& rig, const Ragdoll& doll) const;

private:
    void integrate(Ragdoll& doll) const;
    void hold(const DollRig& rig, Ragdoll& doll) const;
    void pull(Ragdoll& doll, int a, int b, float length) const;
    void pushOut(Ragdoll& doll, const Pusher& pusher) const;
    void separate(Ragdoll& a, Ragdoll& b) const;
    void settle(Ragdoll& doll) const;
    godot::Basis torsoBasis(
        const godot::Vector3& pelvis, const godot::Vector3& left, const godot::Vector3& right) const;
    godot::Transform3D limb(const godot::Transform3D& torso, const godot::Vector3& restRoot,
        const godot::Vector3& restTip, const godot::Vector3& tip) const;
};
