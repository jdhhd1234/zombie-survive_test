#pragma once

#include "building_planner.hpp"
#include "map_data.hpp"
#include "map_placer.hpp"
#include "water_map.hpp"

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/aabb.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector4_array.hpp>
#include <godot_cpp/variant/rect2.hpp>
#include <godot_cpp/variant/typed_array.hpp>
#include <godot_cpp/variant/vector2i.hpp>
#include <godot_cpp/variant/vector3i.hpp>

// 절차적 맵 생성의 무거운 연산만 맡는다: 도로망 분할, 겹침 검사, 땅 칠하기,
// 건물 채우기, 식생 뿌리기. 수치, 모델, 순서는 scripts/map/의 GDScript가 정한다.
//
// 순서: 규칙과 자리 -> plan -> 모델 크기, reserve, close, add_road -> paint_ground
//       -> 건물과 소품 -> plant
class MapGenerator : public godot::RefCounted
{
    GDCLASS(MapGenerator, godot::RefCounted)

public:
    // 규칙. 열쇠가 빠지면 오류를 내고 기본값을 쓴다.
    void setRules(const godot::Dictionary& values);
    void setUseRule(int use, const godot::Dictionary& values);
    void setHabitat(int habitat, const godot::PackedInt32Array& models, const godot::PackedFloat32Array& weights);

    void setCity(const godot::Rect2& rect);
    void addSite(const godot::Vector2& anchor, int use);
    void setDowntown(const godot::Vector2& center);
    void setRail(float z);
    // 6m쯤의 간격으로 놓인 개울의 점
    void setCreek(const godot::PackedVector2Array& points);
    // 도로망과 블록, 구역 자리를 정하고 길을 휜다.
    void plan(std::int64_t seed);

    // 실측 지도: plan 대신 부른다. 길과 자리는 add_road, add_site_rect 등으로 이미 정해져 있다.
    void survey(std::int64_t seed);
    void addSiteRect(const godot::Rect2& rect, int use);
    void setJunctions(const godot::PackedVector2Array& points);
    // uses는 칸마다 USE_* 하나. 왼쪽 위부터 가로로 놓는다.
    void setUseGrid(const godot::Vector2& origin, float cell, int columns, const godot::PackedByteArray& uses);
    void addWater(const godot::PackedVector2Array& shore);
    // 길가에 세울 건물. 용도마다 한 번 부른다.
    void setBuildings(int use, const godot::PackedInt32Array& models, const godot::PackedFloat32Array& weights);
    // 실측한 건물이 없는 길가를 채운다. 세운 건물마다 (x, z, yaw, 모델 번호)
    godot::PackedVector4Array lineRoad(int road, float share, float depth);
    // 철도를 뺀 가장 가까운 길 위의 점. 길이 없으면 point 그대로다.
    godot::Vector2 nearestRoad(const godot::Vector2& point) const;
    // 다리 밑을 뺀 물을 덮는 상자들. 하나에 가운데 x, z와 폭, 깊이
    godot::PackedFloat32Array getWaterBoxes() const;
    godot::TypedArray<godot::Rect2> getSiteRects() const;

    int getBlockCount() const;
    godot::Rect2 getBlockRect(int block) const;
    int getBlockUse(int block) const;
    int getBlockSite(int block) const; // 구역이 아니면 -1
    int getBlockEdge(int block, int edge) const; // 북, 동, 남, 서쪽 길의 등급

    void addRoad(const godot::PackedVector2Array& points, int rank, float width);
    int getRoadCount() const;
    godot::PackedVector2Array getRoadPoints(int road) const;
    int getRoadRank(int road) const;
    float getRoadWidth(int road) const;
    bool isCulDeSac(int road) const;
    godot::PackedVector2Array getJunctions() const;
    // 길의 수: 막다른 길, 삼거리, 네거리
    godot::Vector3i getRoadStats() const;

    void setModelBounds(int model, const godot::AABB& bounds);
    // 건물과 소품을 비울 자리. close는 식생도 심지 않는다.
    void reserve(const godot::Rect2& rect);
    void close(const godot::Rect2& rect);
    void paintGround();
    void paintConcrete(const godot::Vector2& center, const godot::Vector2& size, float yaw);

    int flagsAt(const godot::Vector2& point) const;
    bool tryPlace(int model, const godot::Vector2& center, float yaw, float gap, int forbidden);
    void addModel(int model, const godot::Vector2& center, float yaw);
    // 세운 건물마다 (x, z, yaw, 모델 번호)
    godot::PackedVector4Array lineEdge(int block, int edge, int use, const godot::PackedInt32Array& models,
        const godot::PackedFloat32Array& weights);
    void fillBlock(int block, const godot::PackedInt32Array& models, const godot::PackedFloat32Array& weights);
    void plant();

    // 놓을 자리 (x, z, yaw, scale)의 나열
    godot::PackedFloat32Array getPlacements(int model) const;
    // RGB8 그림: 콘크리트, 흙, 무성함
    godot::PackedByteArray getGround() const;
    godot::Vector2i getGroundSize() const;
    // 그림이 덮는 땅
    godot::Rect2 getGroundRect() const;

protected:
    static void _bind_methods();

private:
    MapRect toRect(const godot::Rect2& rect) const;
    float number(const godot::Dictionary& values, const char* key) const;
    MapChoices toChoices(const godot::PackedInt32Array& models, const godot::PackedFloat32Array& weights) const;
    bool usable(const MapChoices& choices) const;
    bool hasBlock(int block) const;
    bool hasRoad(int road) const;
    bool hasModel(int model) const;
    MapWarp makeWarp() const;
    MapNoise makeNoise() const;
    void findJunctions();
    void bendRoads();

    std::int64_t seed = 0;
    MapRect city;
    MapRules rules;
    std::vector<MapChoices> habitats = std::vector<MapChoices>(HABITAT_COUNT);
    std::vector<MapChoices> frontage = std::vector<MapChoices>(USE_COUNT); // 용도마다 길가의 건물
    MapPlan streets;
    WaterMap waterMap;
    MapCanvas canvas;
    BuildingPlanner buildings = BuildingPlanner(0);
    std::vector<MapPoint> junctions;
    godot::Vector3i roadStats;
};
