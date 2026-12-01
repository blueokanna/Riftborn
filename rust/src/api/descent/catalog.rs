use super::{DescentCard, DescentIntent, DescentTarget};
use flutter_rust_bridge::frb;

pub(super) const RELICS: [(&str, &str); 6] = [
    ("旧工牌", "每回合开始时获得 2 护甲。"),
    ("黑瓷环", "穿门和裂门对撞各多造成 2 点伤害。"),
    ("苔封药管", "战斗获胜后恢复 3 生命。"),
    ("预热电瓶", "每场战斗首回合额外获得 1 能量。"),
    ("纤维护心", "最大生命与当前生命各增加 6。"),
    ("脉冲线圈", "每回合首次由你触发裂门时，抽 1 张牌。"),
];

pub(super) const ENEMY_HP: [u8; 6] = [9, 10, 15, 13, 14, 36];

#[frb(ignore)]
pub(super) fn enemy(kind: u8) -> &'static str {
    [
        "钩足猎犬",
        "灰烬炮手",
        "钟甲卫",
        "育犬祭司",
        "剪钳工",
        "无面督工",
    ][usize::from(kind)]
}

#[frb(ignore)]
pub(super) struct Spec {
    pub name: &'static str,
    pub cost: u8,
    text: &'static str,
    tempered: &'static str,
    art: u8,
    pub target: DescentTarget,
}

const fn card(
    name: &'static str,
    cost: u8,
    target: DescentTarget,
    art: u8,
    text: &'static str,
    tempered: &'static str,
) -> Spec {
    Spec {
        name,
        cost,
        text,
        tempered,
        art,
        target,
    }
}

use DescentTarget::{Empty, Enemy, Lane, SelfTarget};

const CARDS: [Spec; 18] = [
    card(
        "刻门",
        0,
        Empty,
        16,
        "在空地刻下一端裂门。",
        "在空地刻门。获得 3 护甲。",
    ),
    card(
        "牵索",
        1,
        Enemy,
        0,
        "造成 2 伤害，将敌人拉近 1 格。",
        "造成 4 伤害，将敌人拉近 1 格。",
    ),
    card(
        "沉槌",
        2,
        Enemy,
        2,
        "造成 4 伤害，将敌人推远 2 格。",
        "造成 6 伤害，将敌人推远 2 格。",
    ),
    card("架盾", 1, SelfTarget, 3, "获得 6 护甲。", "获得 9 护甲。"),
    card(
        "震针",
        1,
        Enemy,
        5,
        "造成 3 伤害，将敌人推远 1 格。",
        "造成 5 伤害，将敌人推远 1 格。",
    ),
    card(
        "探刃",
        0,
        Enemy,
        11,
        "造成 2 伤害。抽 1 张牌。",
        "造成 4 伤害。抽 1 张牌。",
    ),
    card(
        "走火",
        1,
        Lane,
        10,
        "对选中阵线上的所有敌人造成 3 伤害。",
        "对选中阵线上的所有敌人造成 5 伤害。",
    ),
    card(
        "断拍",
        1,
        Enemy,
        7,
        "造成 1 伤害，打断敌人的意图。",
        "造成 3 伤害，打断敌人的意图。",
    ),
    card(
        "封蜡",
        1,
        Empty,
        8,
        "在空地刻门。获得 4 护甲。",
        "在空地刻门。获得 7 护甲。",
    ),
    card(
        "绞盘",
        1,
        Enemy,
        9,
        "造成 2 伤害，将敌人拉近 2 格。",
        "造成 4 伤害，将敌人拉近 2 格。",
    ),
    card(
        "闸锤",
        1,
        Lane,
        14,
        "从后往前，对该线敌人各造成 1 伤害并推远 1 格。",
        "从后往前，对该线敌人各造成 3 伤害并推远 1 格。",
    ),
    card(
        "破绽",
        1,
        Enemy,
        6,
        "造成 4 伤害。若敌人刚穿过裂门，额外造成 5。",
        "造成 7 伤害。若敌人刚穿过裂门，额外造成 5。",
    ),
    card(
        "锈蚀",
        1,
        Enemy,
        12,
        "剥除敌人全部护甲，造成 3 伤害加剥除值的一半。",
        "剥除敌人全部护甲，造成 5 伤害加剥除值的一半。",
    ),
    card(
        "换匣",
        1,
        SelfTarget,
        13,
        "获得 3 护甲。抽 2 张牌。",
        "获得 5 护甲。抽 2 张牌。",
    ),
    card(
        "重栓",
        1,
        Enemy,
        4,
        "造成 1 伤害，将敌人推远 3 格。",
        "造成 3 伤害，将敌人推远 3 格。",
    ),
    card(
        "回流",
        1,
        SelfTarget,
        15,
        "获得 4 护甲。若本轮已导流，再获得 1 能量。",
        "获得 6 护甲。若本轮已导流，再获得 1 能量。",
    ),
    card(
        "拘束",
        2,
        Enemy,
        1,
        "造成 5 伤害，拉近 1 格并打断敌人的意图。",
        "造成 7 伤害，拉近 1 格并打断敌人的意图。",
    ),
    card(
        "门钉",
        0,
        Empty,
        17,
        "刻门。若两端连通，对新端前后邻格各造成 4 伤害。",
        "刻门。若两端连通，对新端前后邻格各造成 7 伤害。",
    ),
];

#[frb(ignore)]
pub(super) fn spec(id: u8) -> &'static Spec {
    &CARDS[usize::from(id & 127)]
}

#[frb(ignore)]
pub(super) fn cards() -> Vec<DescentCard> {
    CARDS
        .iter()
        .map(|card| DescentCard {
            name: card.name.into(),
            cost: card.cost,
            text: card.text.into(),
            tempered: card.tempered.into(),
            art: card.art,
            target: card.target,
            school: match card.target {
                Empty => 0,
                SelfTarget => 2,
                _ => 1,
            },
        })
        .collect()
}

#[frb(ignore)]
pub(super) fn intent(kind: u8, rank: u8, round: u8, hp: u8) -> (DescentIntent, u8, u8) {
    use DescentIntent::*;
    match kind {
        0 if rank == 0 => (Attack, 5, 0),
        0 => (March, 1, 0),
        1 if rank <= 2 && round % 3 != 1 => (Attack, 5, 2),
        1 if rank == 0 => (Attack, 4, 2),
        1 => (March, 1, 0),
        2 if rank == 0 && round.is_multiple_of(2) => (Attack, 7, 0),
        2 => (Fortify, 3, 0),
        3 if round % 4 == 2 => (Summon, 0, 0),
        3 if rank <= 2 => (Attack, 4, 2),
        3 => (March, 1, 0),
        4 if rank == 0 => (Attack, 8, 0),
        4 => (March, 2, 0),
        5 if round % 3 == 1 && hp > 17 => (Fortify, 5, 0),
        5 if round % 3 == 2 => (Sweep, if hp > 17 { 6 } else { 9 }, 3),
        5 if rank <= 1 => (Attack, 10, 1),
        5 => (March, 2, 0),
        _ => unreachable!(),
    }
}
