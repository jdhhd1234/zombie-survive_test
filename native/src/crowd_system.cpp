#include "crowd_system.hpp"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/error_macros.hpp>

constexpr float UNIT_HEIGHT = 1.8f;

void CrowdSystem::configureLods(const godot::PackedFloat32Array& minPixels, const godot::PackedInt32Array& capacities)
{
    ERR_FAIL_COND_MSG(minPixels.size() != LOD_COUNT || capacities.size() != LOD_COUNT,
        "configure_lods() needs one value per LOD level.");

    for (int lod = 0; lod < LOD_COUNT; ++lod)
    {
        rules[lod] = LodRule{ minPixels[lod], capacities[lod] };
    }
}

void CrowdSystem::setFormation(int group, float speed, float spacing, bool scatter)
{
    ERR_FAIL_COND(group < 0);
    mover.setFormation(groups, group, speed, spacing, scatter);
}

void CrowdSystem::addUnits(int kind, int group, const godot::Vector3& center, int count)
{
    ERR_FAIL_COND(group < 0 || kind < 0 || kind >= UNIT_KIND_COUNT);
    mover.addUnits(crowd, groups, kind, group, center.x, center.z, count);
}

int CrowdSystem::removeUnits(int group, int count)
{
    return mover.removeUnits(crowd, groups, group, count);
}

void CrowdSystem::setGroupTarget(int group, const godot::Vector3& target)
{
    ERR_FAIL_COND(group < 0);
    setGroupOrder(group, target, 0.0f);
}

void CrowdSystem::setGroupOrder(int group, const godot::Vector3& target, float radius)
{
    ERR_FAIL_COND(group < 0);
    mover.setTarget(groups, group, target.x, target.z);
    // 새 명령을 받으면 전투로 빈 자리를 메워 대열을 다시 짠다.
    mover.regroup(crowd, groups, group);
    // 플레이어 명령은 분대 AI에게 간다. 분대가 작전 상태와 역할을 정하고 병사가 따른다.
    combat.brief(crowd, group, target.x, target.z, radius);
}

godot::Vector3 CrowdSystem::getGroupCenter(int group) const
{
    float x = 0.0f;
    float z = 0.0f;
    mover.findCenter(crowd, group, x, z);
    return godot::Vector3(x, 0.0f, z);
}

int CrowdSystem::getGroupSize(int group) const
{
    return mover.countGroup(crowd, group);
}

bool CrowdSystem::isGroupMoving(int group) const
{
    return mover.isMoving(crowd, groups, group);
}

int CrowdSystem::getUnitCount() const
{
    return static_cast<int>(crowd.x.size());
}

void CrowdSystem::update(float delta)
{
    mover.update(crowd, groups, delta);
}

void CrowdSystem::updateCombat(float delta, bool hasAmmo)
{
    combat.update(crowd, groups, hasAmmo, delta);
    mover.removeDead(crowd);
}

void CrowdSystem::setGroupSkill(int group, float skill)
{
    ERR_FAIL_COND(group < 0);
    mover.setSkill(groups, group, skill);
}

void CrowdSystem::alertGroup(int group)
{
    combat.alertGroup(crowd, group);
}

void CrowdSystem::setCombatSeed(int seed)
{
    combat.setSeed(seed);
}

int CrowdSystem::getCombatDeaths(int group) const
{
    return combat.getDeaths(group);
}

int CrowdSystem::getCombatShots(int group) const
{
    return combat.getShots(group);
}

int CrowdSystem::getGroupPanic(int group) const
{
    return combat.getBroken(group);
}

int CrowdSystem::getGroupContacts(int group) const
{
    return combat.getContacts(group);
}

int CrowdSystem::getGroupTactic(int group) const
{
    return combat.getTactic(group);
}

int CrowdSystem::getGroupPhase(int group) const
{
    return combat.getPhase(group);
}

void CrowdSystem::setRadioEnabled(bool enabled)
{
    combat.setRadioEnabled(enabled);
}

void CrowdSystem::setTacticsEnabled(bool enabled)
{
    combat.setTacticsEnabled(enabled);
}

void CrowdSystem::setUnitClips(int kind, const godot::PackedFloat32Array& table)
{
    ERR_FAIL_COND(kind < 0 || kind >= UNIT_KIND_COUNT);
    ERR_FAIL_COND_MSG(table.size() != POSE_COUNT * CLIP_FIELDS, "set_unit_clips() needs POSE_COUNT * 4 values.");
    animator.setClips(kind, table);
}

void CrowdSystem::updateRender(godot::Camera3D* camera, float viewportHeight, float delta)
{
    ERR_FAIL_NULL(camera);

    culler.computeScreenPixels(
        crowd,
        camera->get_camera_projection(),
        camera->get_global_transform().affine_inverse(),
        viewportHeight,
        UNIT_HEIGHT,
        lodData.screenPixels);
    lodData.lod.resize(crowd.x.size(), LOD_HIDDEN);

    selector.selectLods(rules, lodData);
    animator.advance(crowd, delta);
    writer.write(crowd, lodData.lod, animator.getFrames());
}

godot::PackedFloat32Array CrowdSystem::getBuffer(int kind, int lod) const
{
    ERR_FAIL_COND_V(!isValidSlot(kind, lod), godot::PackedFloat32Array());
    return writer.getBuffer(kind, lod);
}

int CrowdSystem::getVisibleCount(int kind, int lod) const
{
    ERR_FAIL_COND_V(!isValidSlot(kind, lod), 0);
    return writer.getCount(kind, lod);
}

int CrowdSystem::getCapacity(int kind, int lod) const
{
    ERR_FAIL_COND_V(!isValidSlot(kind, lod), 0);
    return writer.getCapacity(kind, lod);
}

bool CrowdSystem::isValidSlot(int kind, int lod) const
{
    return kind >= 0 && kind < UNIT_KIND_COUNT && lod >= 0 && lod < LOD_COUNT;
}

void CrowdSystem::_bind_methods()
{
    using godot::ClassDB;
    using godot::D_METHOD;

    ClassDB::bind_method(D_METHOD("configure_lods", "min_pixels", "capacities"), &CrowdSystem::configureLods);
    ClassDB::bind_method(D_METHOD("set_formation", "group", "speed", "spacing", "scatter"), &CrowdSystem::setFormation);
    ClassDB::bind_method(D_METHOD("add_units", "kind", "group", "center", "count"), &CrowdSystem::addUnits);
    ClassDB::bind_method(D_METHOD("remove_units", "group", "count"), &CrowdSystem::removeUnits);
    ClassDB::bind_method(D_METHOD("set_group_target", "group", "target"), &CrowdSystem::setGroupTarget);
    ClassDB::bind_method(D_METHOD("set_group_order", "group", "target", "radius"), &CrowdSystem::setGroupOrder);
    ClassDB::bind_method(D_METHOD("get_group_center", "group"), &CrowdSystem::getGroupCenter);
    ClassDB::bind_method(D_METHOD("get_group_size", "group"), &CrowdSystem::getGroupSize);
    ClassDB::bind_method(D_METHOD("is_group_moving", "group"), &CrowdSystem::isGroupMoving);
    ClassDB::bind_method(D_METHOD("get_unit_count"), &CrowdSystem::getUnitCount);
    ClassDB::bind_method(D_METHOD("update", "delta"), &CrowdSystem::update);
    ClassDB::bind_method(D_METHOD("update_combat", "delta", "has_ammo"), &CrowdSystem::updateCombat);
    ClassDB::bind_method(D_METHOD("set_group_skill", "group", "skill"), &CrowdSystem::setGroupSkill);
    ClassDB::bind_method(D_METHOD("set_combat_seed", "seed"), &CrowdSystem::setCombatSeed);
    ClassDB::bind_method(D_METHOD("alert_group", "group"), &CrowdSystem::alertGroup);
    ClassDB::bind_method(D_METHOD("get_combat_deaths", "group"), &CrowdSystem::getCombatDeaths);
    ClassDB::bind_method(D_METHOD("get_combat_shots", "group"), &CrowdSystem::getCombatShots);
    ClassDB::bind_method(D_METHOD("get_group_panic", "group"), &CrowdSystem::getGroupPanic);
    ClassDB::bind_method(D_METHOD("get_group_contacts", "group"), &CrowdSystem::getGroupContacts);
    ClassDB::bind_method(D_METHOD("get_group_tactic", "group"), &CrowdSystem::getGroupTactic);
    ClassDB::bind_method(D_METHOD("get_group_phase", "group"), &CrowdSystem::getGroupPhase);
    ClassDB::bind_method(D_METHOD("set_radio_enabled", "enabled"), &CrowdSystem::setRadioEnabled);
    ClassDB::bind_method(D_METHOD("set_tactics_enabled", "enabled"), &CrowdSystem::setTacticsEnabled);
    ClassDB::bind_method(D_METHOD("set_unit_clips", "kind", "table"), &CrowdSystem::setUnitClips);
    ClassDB::bind_method(D_METHOD("update_render", "camera", "viewport_height", "delta"), &CrowdSystem::updateRender);
    ClassDB::bind_method(D_METHOD("get_buffer", "kind", "lod"), &CrowdSystem::getBuffer);
    ClassDB::bind_method(D_METHOD("get_visible_count", "kind", "lod"), &CrowdSystem::getVisibleCount);
    ClassDB::bind_method(D_METHOD("get_capacity", "kind", "lod"), &CrowdSystem::getCapacity);

    BIND_CONSTANT(UNIT_KIND_COUNT);
    BIND_CONSTANT(LOD_COUNT);
    BIND_CONSTANT(POSE_COUNT);
    BIND_CONSTANT(CLIP_FIELDS);
    BIND_CONSTANT(POSE_IDLE);
    BIND_CONSTANT(POSE_MOVE);
    BIND_CONSTANT(POSE_FIRE);
    BIND_CONSTANT(POSE_FIRE_MOVE);
    BIND_CONSTANT(POSE_RELOAD);
    BIND_CONSTANT(POSE_WOUNDED);
    BIND_CONSTANT(POSE_WORK);
    BIND_CONSTANT(POSE_ATTACK);
    BIND_CONSTANT(SQUAD_ADVANCE);
    BIND_CONSTANT(SQUAD_FIX);
    BIND_CONSTANT(SQUAD_FLANK);
    BIND_CONSTANT(SQUAD_ASSAULT);
    BIND_CONSTANT(SQUAD_RECOVER);
    BIND_CONSTANT(PHASE_ADVANCE);
    BIND_CONSTANT(PHASE_TAKE);
    BIND_CONSTANT(PHASE_CLEAR);
    BIND_CONSTANT(PHASE_HOLD);
    BIND_CONSTANT(PHASE_DONE);
}
