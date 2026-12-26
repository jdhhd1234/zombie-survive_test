#pragma once

#include <cstdint>
#include <vector>

// 절차적 맵 생성에 쓰는 자료형. 좌표는 모두 미터이고 x는 동쪽, z는 남쪽이다.

// 블록 용도
constexpr int USE_NONE = 0; // 도시 밖의 들판
constexpr int USE_HOUSES = 1;
constexpr int USE_APARTMENTS = 2;
constexpr int USE_COMMERCIAL = 3;
constexpr int USE_DOWNTOWN = 4;
constexpr int USE_INDUSTRY = 5;
constexpr int USE_SCHOOL = 6;
constexpr int USE_PARK = 7;
constexpr int USE_RURAL = 8;
constexpr int USE_COUNT = 9;

// 길의 등급. 큰 숫자가 위에 덮인다.
constexpr int ROAD_LOCAL = 0;
constexpr int ROAD_COLLECTOR = 1;
constexpr int ROAD_ARTERIAL = 2;
constexpr int ROAD_RAIL = 3;
constexpr int ROAD_COUNT = 4;

// 식생이 자라는 곳. 야생 나무는 서쪽 표에서 동쪽 표로 서서히 바뀐다.
constexpr int HABITAT_WEST = 0;
constexpr int HABITAT_EAST = 1;
constexpr int HABITAT_CREEK = 2;
constexpr int HABITAT_TOWN = 3;
constexpr int HABITAT_BRUSH = 4;      // 마른 땅의 덤불
constexpr int HABITAT_BRUSH_WET = 5;  // 개울가와 마당의 덤불
constexpr int HABITAT_GRASS = 6;
constexpr int HABITAT_COUNT = 7;

struct MapPoint
{
    float x = 0.0f;
    float z = 0.0f;
};

struct MapRect
{
    float x0 = 0.0f;
    float z0 = 0.0f;
    float x1 = 0.0f;
    float z1 = 0.0f;
};

// 회전한 직사각형. yaw는 Godot의 Y축 회전(라디안)과 같다.
struct MapBox
{
    MapPoint center;
    float halfX = 0.0f;
    float halfZ = 0.0f;
    float yaw = 0.0f;
};

struct MapRoad
{
    std::vector<MapPoint> points; // 휘기 전에는 양 끝점, 휜 뒤에는 촘촘한 꺾은선
    int rank = ROAD_LOCAL;
    float width = 0.0f;
    bool culDeSac = false;
};

// 길 안쪽의 블록. 휘기 전 좌표다. edges는 북, 동, 남, 서쪽 길의 등급이다.
struct MapBlock
{
    MapRect rect;
    int edges[4] = { ROAD_LOCAL, ROAD_LOCAL, ROAD_LOCAL, ROAD_LOCAL };
    int use = USE_NONE;
    int site = -1;
};

// 게임이 구역으로 쓰는 자리. anchor를 품은 블록이 구역이 된다.
struct MapSite
{
    MapPoint anchor;
    int use = USE_HOUSES;
    MapRect rect;
};

struct MapPlacement
{
    int model = 0;
    float x = 0.0f;
    float z = 0.0f;
    float yaw = 0.0f;
    float scale = 1.0f;
};

// 모델 바닥의 크기와, 원점에서 바닥 중심까지의 거리
struct MapFootprint
{
    float sizeX = 4.0f;
    float sizeZ = 4.0f;
    float centerX = 0.0f;
    float centerZ = 0.0f;
};

// 용도별 수치. 값은 GDScript의 texas_rules.gd가 넘긴다.
struct UseRule
{
    float blockMin = 50.0f;      // 블록 짧은 변의 최소
    float blockShortMax = 82.0f; // 짧은 변의 최대
    float blockLongMax = 178.0f; // 긴 변의 최대
    float setback = 6.5f;        // 길에서 건물까지
    float lotChance = 0.0f;      // 길가 한 자리에 건물이 서는 확률
    float innerChance = 0.0f;    // 블록 안쪽에 건물이 서는 확률
    float treeRate = 1.0f;       // 나무가 자라는 정도(들판이 1)
    float concrete = 0.0f;       // 바닥이 콘크리트인 정도
    float lush = 0.0f;           // 풀이 무성한 정도
};

struct MapRules
{
    float roadWidths[ROAD_COUNT] = { 10.0f, 12.0f, 16.0f, 12.0f };
    float snap = 0.0f;         // 이미 난 길에 맞춰 네거리를 만들 확률
    float snapDowntown = 0.0f;
    float culDeSac = 0.0f;     // 주택 블록을 넓게 남기고 막다른 길을 낼 확률
    float warp = 0.0f;         // 길이 휘는 폭
    float alley = 5.8f;        // 건물 사이 간격
    float downtownRadius = 0.0f;
    float midtownRadius = 0.0f;
    // 잡음(0~1)이 이 값을 넘는 곳의 용도를 바꾼다.
    float industryOver = 1.0f;
    float commercialOver = 1.0f;
    float ruralOver = 1.0f;
    float apartmentsOver = 1.0f;
    float parkShare = 0.0f;
    float schoolShare = 0.0f;
    float creekTrees = 0.0f;   // 개울가에 나무가 서는 확률
    float siteTrees = 1.0f;    // 싸움터인 구역에서 나무를 줄이는 비율
    float brushWild = 0.0f;    // 풀 대신 덤불을 고르는 확률
    float brushTown = 0.0f;
    UseRule uses[USE_COUNT];
};

// 가중치를 두고 고르는 모델 목록
struct MapChoices
{
    std::vector<int> models;
    std::vector<float> weights;
};

// 실측 지도의 토지 이용. 칸마다 USE_* 하나
struct MapUseGrid
{
    float x = 0.0f;
    float z = 0.0f;
    float cell = 20.0f;
    int columns = 0;
    std::vector<std::uint8_t> uses;
};

// 도로망 계획의 결과
struct MapPlan
{
    MapPoint downtown;
    float railZ = 0.0f;
    std::vector<MapSite> sites;
    std::vector<MapBlock> blocks;
    std::vector<MapRoad> roads;
    std::vector<MapPoint> creek;
    std::vector<std::vector<MapPoint>> water; // 강과 못의 둘레
    MapUseGrid useGrid;
};
