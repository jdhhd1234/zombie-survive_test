#pragma once

#include "crowd_buffer_writer.hpp"
#include "crowd_culler.hpp"
#include "crowd_mover.hpp"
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

    void update(float delta);

    // 전투 한 단계를 진행하고 죽은 유닛을 지운다. 결과는 get_combat_*로 읽는다.
    void updateCombat(float delta, bool hasAmmo);
    void setGroupSkill(int group, float skill);
    void alertGroup(int group);
    void setCombatSeed(int seed);
    int getCombatDeaths(int group) const;
    int getCombatShots(int group) const;
    int getGroupPanic(int group) const;
    float getGroupLinks(int group) const;
    int getGroupNetworks(int group) const;
    bool getGroupHasRadio(int group) const;
    float getGroupKnowledge(int group) const;
    void setNetworkEnabled(bool enabled);
    void setCommandEnabled(bool enabled);
    int getGroupMission(int group) const;
    float getGroupOrderReach(int group) const;

    void updateRender(godot::Camera3D* camera, float viewportHeight);
    godot::PackedFloat32Array getBuffer(int kind, int lod) const;
    int getVisibleCount(int kind, int lod) const;
    int getCapacity(int kind, int lod) const;

protected:
    static void _bind_methods();

private:
    bool isValidSlot(int kind, int lod) const;

    CrowdData crowd;
    GroupData groups;
    CrowdMover mover;
    SquadCombat combat;
    CrowdCuller culler;
    LodSelector selector;
    CrowdBufferWriter writer;
    UnitLodData lodData;
    std::array<LodRule, LOD_COUNT> rules{};
};
