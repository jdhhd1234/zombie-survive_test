#pragma once

#include "body_collider.hpp"
#include "crowd_buffer_writer.hpp"
#include "crowd_culler.hpp"
#include "crowd_mover.hpp"
#include "nav_world.hpp"
#include "unit_animator.hpp"
#include "ai/air_gunner.hpp"
#include "ai/cohesion_data.hpp"
#include "ai/squad_cohesion.hpp"
#include "ai/squad_combat.hpp"
#include "unit_lod.hpp"
#include "vision_map.hpp"

#include <godot_cpp/classes/camera3d.hpp>
#include <godot_cpp/classes/ref_counted.hpp>

// 모든 개별 유닛(병사, 좀비, 민간인)의 이동, 전투, 화면 표시를 GDScript에 연결한다.
// 계산은 CrowdMover, SquadCohesion, SquadCombat, CrowdCuller, LodSelector, CrowdBufferWriter가 맡는다.
class CrowdSystem : public godot::RefCounted
{
    GDCLASS(CrowdSystem, godot::RefCounted)

public:
    void configureLods(const godot::PackedFloat32Array& minPixels, const godot::PackedInt32Array& capacities);
    void setFormation(int group, float speed, float spacing, bool scatter);
    void addUnits(int kind, int group, const godot::Vector3& center, int count);
    int removeUnits(int group, int count);
    // 무리의 보통 좀비 count마리를 특수 좀비(kind)로 바꾸고 바꾼 수를 돌려준다.
    int mutateUnits(int group, int kind, int count);
    bool isZombieKind(int kind) const;
    void setGroupTarget(int group, const godot::Vector3& target);
    godot::Vector3 getGroupCenter(int group) const;
    int getGroupSize(int group) const;
    bool isGroupMoving(int group) const;
    int getUnitCount() const;

    // 건물과 소품의 바닥 모양. size는 회전 전 (X, Z) 길이, yaw는 라디안이다.
    // 돌려주는 번호로 remove_obstacle을 부른다. height는 나는 좀비가 넘어야 할 높이다.
    int addObstacle(const godot::Vector3& center, const godot::Vector2& size, float yaw, bool cover, float height);
    void removeObstacle(int index);
    // 가로등처럼 가는 원기둥. 몸은 막지만 길찾기는 막지 않는다.
    void addPost(const godot::Vector3& center, float width);
    void clearObstacles();
    // 전차처럼 움직이는 큰 물체. 하나에 BODY_FIELDS개(x, z, yaw, 폭, 길이)
    void setBodies(const godot::PackedFloat32Array& values);
    // 좀비가 노리는 차량. 형식은 setBodies와 같고 번호는 넣은 순서다.
    void setVehicles(const godot::PackedFloat32Array& values);
    // 마지막 전투 단계에 차량마다 물려서 받은 피해와 폭발로 받은 피해
    godot::PackedFloat32Array getVehicleBites() const;
    godot::PackedFloat32Array getVehicleBlasts() const;
    // 마지막 전투 단계의 큰 폭발. 하나에 BLAST_EVENT_FIELDS개(x, z, 반지름, 피해, 부머면 1)
    godot::PackedFloat32Array getBlastEvents() const;
    // 유닛 크기의 원이 장애물과 겹치면 바깥으로 옮긴 자리
    godot::Vector3 pushOut(const godot::Vector3& point) const;
    int getObstacleCount() const;
    int getCoverCount() const;
    bool isNavBlocked(const godot::Vector3& point) const;

    // 개발용 측정(tools/perf.py). 켜면 처음부터 다시 잰다.
    void setProfiling(bool on);
    // 켠 뒤로 쌓인 구간별 시간(ms)과 센 양을 돌려주고 0으로 되돌린다.
    godot::Dictionary takeProfile();

    void update(float delta);

    // 전투 한 단계를 진행하고 죽은 유닛을 지운다. 결과는 get_combat_*로 읽는다.
    void updateCombat(float delta, bool hasAmmo);
    // 전차처럼 무리에 속하지 않는 무기의 피해. 다음 update_combat에서 적용한다.
    // hostile이면 병사, 생존자, 차량도 다친다.
    void addStrike(const godot::Vector3& from, const godot::Vector3& at, float radius, float damage, bool loud,
        bool hostile);
    // center에서 radius 안에 살아 있는 좀비의 (x, z)
    godot::PackedVector2Array getZombiesNear(const godot::Vector3& center, float radius) const;
    // center에서 radius 안에 살아 있는, 종류가 kind인 유닛의 (x, z)
    godot::PackedVector2Array getKindNear(int kind, const godot::Vector3& center, float radius) const;
    // 공격 헬기가 겨눌 곳 둘: 가장 가까운 좀비(x, 거리, z), 가장 빽빽한 곳(x, 좀비 수, z). 없으면 비어 있다.
    godot::PackedVector3Array findAirTargets(const godot::Vector3& from, float heading, float arc, float range);
    // 거쳐 갈 점. 마지막은 to다. 길이 없으면 비어 있다.
    godot::PackedVector3Array findPath(const godot::Vector3& from, const godot::Vector3& to);
    void setGroupSkill(int group, float skill);
    void setCombatSeed(int seed);
    int getCombatDeaths(int group) const;
    int getCombatShots(int group) const;
    // 마지막 전투 단계에 이 무리의 병사가 총으로 죽인 좀비 수
    int getCombatKills(int group) const;
    // 마지막 전투 단계의 사격 기록. 한 발에 SHOT_EVENT_FIELDS개(쏜 x, z, 맞은 곳 x, z, 명중 여부, 표적 높이)
    godot::PackedFloat32Array getShotEvents() const;
    // 마지막 전투 단계에 울부짖은 좀비 위치. 한 번에 x, z
    godot::PackedFloat32Array getShoutEvents() const;
    // 마지막 전투 단계에 죽은 유닛. 하나에 DEATH_EVENT_FIELDS개(x, z, 방향, 종류, 남아돈 피해)
    godot::PackedFloat32Array getDeathEvents() const;
    int getAlertedZombieCount() const;
    // 무리에서 지금 state(SOLDIER_*) 상태인 병사 수
    int getGroupStateCount(int group, int state) const;

    // 시야를 다시 계산한다. 병사는 스스로 보고, spotters는 그 밖의 관측자(x, 시야 반지름, z)다.
    void updateVision(const godot::PackedVector3Array& spotters);
    bool isSeen(const godot::Vector3& point) const;
    // 시야 격자(VISION_WIDTH x VISION_HEIGHT). 보이는 칸은 255
    godot::PackedByteArray getVision() const;
    // 보이는 좀비가 있는 칸만 담는다: 칸 모서리 x, 좀비 수, 칸 모서리 z
    godot::PackedVector3Array getZombieDensity() const;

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
    std::vector<NavObstacle> toBoxes(const godot::PackedFloat32Array& values) const;
    godot::PackedFloat32Array toPacked(const std::vector<float>& values) const;
    godot::PackedByteArray toBytes(const std::vector<std::uint8_t>& values) const;

    CrowdData crowd;
    GroupData groups;
    NavWorld nav;
    CrowdMover mover;
    SquadCohesion cohesion;
    CohesionData cohesionData;
    BodyCollider bodies;
    SquadCombat combat;
    AirGunner airGunner;
    VisionMap vision;
    CrowdCuller culler;
    LodSelector selector;
    UnitAnimator animator;
    CrowdBufferWriter writer;
    UnitLodData lodData;
    Profiler profiler;
    std::array<LodRule, LOD_COUNT> rules{};
};
