#pragma once

#include "spatial_grid.hpp"

#include <cstdint>
#include <vector>

// 한 전투 단계 동안 쓰는 중간 계산값. 유닛 배열과 같은 인덱스를 쓴다.
struct CombatScratch
{
    SpatialGrid preyGrid; // 좀비가 노리는 사람: 병사와 민간인
    SpatialGrid zombieGrid;
    std::vector<std::uint8_t> isSoldier;
    std::vector<std::uint8_t> isPrey;
    std::vector<std::uint8_t> isZombie;

    std::vector<int> threatTarget; // 좀비: 노리는 사람, 없으면 -1
    std::vector<float> threatDist; // 좀비: 노리는 사람까지 거리

    std::vector<int> vehicleTarget; // 좀비: 노리는 차량 번호, 없으면 -1. 거리는 threatDist에 담는다
    std::vector<float> vehicleX;    // 노리는 차체에서 가장 가까운 점
    std::vector<float> vehicleZ;

    std::vector<int> nearby; // 격자 검색 결과를 담는 버퍼
};

// 마지막 전투 단계의 결과. 무리 번호가 곧 인덱스다.
struct CombatReport
{
    std::vector<int> deaths;
    std::vector<int> shots;
    std::vector<int> kills; // 병사 무리가 총으로 죽인 좀비 수. 전차와 포격은 세지 않는다
    // 이번 단계의 사격 한 발마다 SHOT_EVENT_FIELDS개: 쏜 x, z, 맞은 곳 x, z, 명중(1) 또는 빗나감(0), 표적 높이
    std::vector<float> shotEvents;
    // 이번 단계에 울부짖은 좀비 위치. 한 번에 x, z 두 개
    std::vector<float> shoutEvents;
    // 이번 단계에 죽은 유닛마다 DEATH_EVENT_FIELDS개: x, z, 방향, 종류, 남아돈 피해(깔리면 아주 크다)
    std::vector<float> deathEvents;
    // 이번 단계의 큰 폭발마다 BLAST_EVENT_FIELDS개: x, z, 반지름, 피해, 부머가 터졌으면 1
    std::vector<float> blastEvents;
    std::vector<float> vehicleDamage; // 차량마다 이번 단계에 물린 피해
    std::vector<float> vehicleBlast;  // 차량마다 이번 단계에 폭발로 받은 피해
};

constexpr int BLAST_EVENT_FIELDS = 5;
constexpr int SHOT_EVENT_FIELDS = 6;
constexpr int DEATH_EVENT_FIELDS = 5;

// 병사가 아닌 무기(전차 등)가 준 피해. 다음 전투 단계에서 반지름 안의 좀비에게 적용한다.
struct Strike
{
    float fromX = 0.0f; // 쏜 곳
    float fromZ = 0.0f;
    float x = 0.0f; // 맞은 곳
    float z = 0.0f;
    float radius = 0.0f;
    float damage = 0.0f; // 한가운데의 피해. 가장자리로 갈수록 준다
    bool loud = false;   // true면 좀비가 쏜 곳의 소리를 듣는다
    bool hostile = false; // true면 병사, 생존자, 차량도 다친다
};
