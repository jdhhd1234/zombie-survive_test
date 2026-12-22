#pragma once

#include "crowd_buffer_writer.hpp"
#include "crowd_culler.hpp"
#include "crowd_mover.hpp"
#include "nav_world.hpp"
#include "unit_animator.hpp"
#include "ai/squad_combat.hpp"
#include "unit_lod.hpp"

#include <godot_cpp/classes/camera3d.hpp>
#include <godot_cpp/classes/ref_counted.hpp>

// 모든 개별 유닛(병사, 좀비, 민간인)의 이동, 전투, 화면 표시를 GDScript에 연결한다.
// 계산은 CrowdMover, SquadCombat, CrowdCuller, LodSelector, CrowdBufferWriter가 맡는다.
class CrowdSystem : public godot::RefCounted
{
    GDCLASS(CrowdSystem, godot::RefCounted)

public:
    void configureLods(const godot::PackedFloat32Array& minPixels, const godot::PackedInt32Array& capacities);
    void setFormation(int group, float speed, float spacing, bool scatter);
    void addUnits(int kind, int group, const godot::Vector3& center, int count);
    int removeUnits(int group, int count);
    void setGroupTarget(int group, const godot::Vector3& target);
    godot::Vector3 getGroupCenter(int group) const;
    int getGroupSize(int group) const;
    bool isGroupMoving(int group) const;
    int getUnitCount() const;

    // 건물과 소품의 바닥 모양. size는 회전 전 (X, Z) 길이, yaw는 라디안이다.
    void addObstacle(const godot::Vector3& center, const godot::Vector2& size, float yaw, bool cover);
    void clearObstacles();
    int getObstacleCount() const;
    int getCoverCount() const;
    bool isNavBlocked(const godot::Vector3& point) const;

    void update(float delta);

    // 전투 한 단계를 진행하고 죽은 유닛을 지운다. 결과는 get_combat_*로 읽는다.
    void updateCombat(float delta, bool hasAmmo);
    void setGroupSkill(int group, float skill);
    void setCombatSeed(int seed);
    int getCombatDeaths(int group) const;
    int getCombatShots(int group) const;
    // 마지막 전투 단계의 사격 기록. 한 발에 SHOT_EVENT_FIELDS개(쏜 x, z, 맞은 곳 x, z, 명중 여부)
    godot::PackedFloat32Array getShotEvents() const;
    // 마지막 전투 단계에 울부짖은 좀비 위치. 한 번에 x, z
    godot::PackedFloat32Array getShoutEvents() const;
    int getAlertedZombieCount() const;
    // 무리에서 지금 state(SOLDIER_*) 상태인 병사 수
    int getGroupStateCount(int group, int state) const;

    // table: 동작 자리(POSE_*)마다 시작 프레임, 프레임 수, 기준 속도, 반복 여부.
    void setUnitClips(int kind, const godot::PackedFloat32Array& table);
    void updateRender(godot::Camera3D* camera, float viewportHeight, float delta);
    godot::PackedFloat32Array getBuffer(int kind, int lod) const;
    int getVisibleCount(int kind, int lod) const;
    int getCapacity(int kind, int lod) const;

protected:
    static void _bind_methods();

private:
    bool isValidSlot(int kind, int lod) const;
    godot::PackedFloat32Array toPacked(const std::vector<float>& values) const;

    CrowdData crowd;
    GroupData groups;
    NavWorld nav;
    CrowdMover mover;
    SquadCombat combat;
    CrowdCuller culler;
    LodSelector selector;
    UnitAnimator animator;
    CrowdBufferWriter writer;
    UnitLodData lodData;
    std::array<LodRule, LOD_COUNT> rules{};
};
