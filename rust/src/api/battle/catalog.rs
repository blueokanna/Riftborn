use flutter_rust_bridge::frb;

#[frb(ignore)]
#[derive(Clone, Copy)]
pub(super) enum CardEffect {
    Push(i16),
    Ward(i16),
    Repair(i16),
    Center,
    Amplify(i16, i16),
    Cut(i16),
    Backstroke,
    Seek(i16, i16),
    SetFold,
    BesideFold,
    Hold(i16),
    Draw,
    Anchor(i16),
}

use CardEffect::*;

#[frb(ignore)]
pub(super) struct FracturePrint {
    pub name: &'static str,
    pub cost: u8,
    pub text: &'static str,
    pub effects: &'static [CardEffect],
}

use FracturePrint as Print;

pub(super) const PRINTS: [Print; 18] = [
    Print {
        name: "断弦",
        cost: 1,
        text: "向敌方推进 5 格。",
        effects: &[Push(5)],
    },
    Print {
        name: "分光",
        cost: 1,
        text: "推进 3 格，获得 3 点护盾。",
        effects: &[Push(3), Ward(3)],
    },
    Print {
        name: "沉槌",
        cost: 2,
        text: "推进 10 格。",
        effects: &[Push(10)],
    },
    Print {
        name: "叠盾",
        cost: 1,
        text: "获得 6 点护盾。",
        effects: &[Ward(6)],
    },
    Print {
        name: "摆钟",
        cost: 1,
        text: "向中点移动最多 4 格。已在中点时，向前推进 2 格。",
        effects: &[Center],
    },
    Print {
        name: "反镜",
        cost: 2,
        text: "身后有折点或回响时，后推 8 格。否则前推 4 格。",
        effects: &[Backstroke],
    },
    Print {
        name: "牵线",
        cost: 0,
        text: "推进 1 格。",
        effects: &[Push(1)],
    },
    Print {
        name: "上弦",
        cost: 1,
        text: "推进 2 格。场上有折点或回响时，推进 6 格。",
        effects: &[Amplify(2, 6)],
    },
    Print {
        name: "孢灯",
        cost: 1,
        text: "回复 4 点生命，获得 2 点护盾。",
        effects: &[Repair(4), Ward(2)],
    },
    Print {
        name: "日切",
        cost: 2,
        text: "清空敌方护盾，再推进 7 格。",
        effects: &[Cut(80), Push(7)],
    },
    Print {
        name: "双信",
        cost: 1,
        text: "推进 3 格，随后抽 1 张。",
        effects: &[Push(3), Draw],
    },
    Print {
        name: "撕页",
        cost: 1,
        text: "削去敌方最多 5 点护盾，再推进 4 格。",
        effects: &[Cut(5), Push(4)],
    },
    Print {
        name: "釉壳",
        cost: 2,
        text: "获得 6 点护盾和 3 点锚定。",
        effects: &[Ward(6), Anchor(3)],
    },
    Print {
        name: "浮砝",
        cost: 1,
        text: "获得 3 点锚定。若有折点，沿裂纹所在的一侧移到折点旁边。",
        effects: &[Anchor(3), BesideFold],
    },
    Print {
        name: "折灯",
        cost: 1,
        text: "场上没有折点时，在裂纹前方最近的刻度设一个。获得 3 点护盾。",
        effects: &[SetFold, Ward(3)],
    },
    Print {
        name: "墨涡",
        cost: 0,
        text: "获得 2 点锚定。锚定抵消敌方推进。",
        effects: &[Anchor(2)],
    },
    Print {
        name: "织机",
        cost: 1,
        text: "朝折点推进 6 格。没有折点则追向回响，两者都没有则前进 3 格。",
        effects: &[Seek(6, 3)],
    },
    Print {
        name: "双籽",
        cost: 2,
        text: "推进 8 格。撞中后停在折点。回复 2 点生命。",
        effects: &[Hold(8), Repair(2)],
    },
];

pub(super) const DECKS: [[u8; 10]; 3] = [
    [0, 0, 1, 2, 3, 6, 6, 7, 9, 14],
    [0, 1, 3, 4, 5, 5, 11, 12, 13, 16],
    [0, 1, 2, 3, 6, 10, 14, 15, 16, 17],
];

pub(super) const RIVALS: [(&str, i16, [u8; 10]); 4] = [
    ("剥声人", 24, [0, 0, 1, 2, 3, 4, 6, 7, 10, 11]),
    ("拾镜匠", 30, [0, 1, 2, 3, 5, 8, 12, 13, 14, 16]),
    ("逆拍客", 36, [0, 1, 4, 5, 7, 11, 14, 15, 16, 17]),
    ("无昼织主", 37, [0, 2, 5, 7, 9, 10, 13, 14, 16, 17]),
];
