use flutter_rust_bridge::frb;

const BEATS: usize = 5;
const ENERGY: u8 = 3;
const HAND: usize = 5;
const LAST_ROUND: u8 = 18;
const EMPTY: i8 = -1;
const SEATS: [&str; 2] = ["青弦", "赤弦"];

#[derive(Clone, Copy)]
enum Effect {
    Hit(u8),
    Pierce(u8, u8),
    Guard(u8),
    Heal(u8),
    Charge(u8),
    Mark(u8),
    Dampen(u8),
    Reflect(u8),
    Strip(u8),
    CutOrGuard,
    Patch,
    Convert,
    Wind,
    Weave,
}

use Effect::*;

struct Print {
    name: &'static str,
    cost: u8,
    main: &'static [Effect],
    link: &'static [Effect],
    main_text: &'static str,
    link_text: &'static str,
}

const PRINTS: [Print; 18] = [
    Print {
        name: "断弦",
        cost: 1,
        main: &[Hit(5)],
        link: &[Hit(3)],
        main_text: "造成 5 点伤害",
        link_text: "造成 3 点伤害",
    },
    Print {
        name: "分光",
        cost: 1,
        main: &[Hit(3), Guard(3)],
        link: &[Guard(4)],
        main_text: "造成 3 点伤害，获得 3 点护盾",
        link_text: "获得 4 点护盾",
    },
    Print {
        name: "沉槌",
        cost: 2,
        main: &[Hit(10)],
        link: &[Mark(3)],
        main_text: "造成 10 点伤害",
        link_text: "施加 3 点裂痕",
    },
    Print {
        name: "叠盾",
        cost: 1,
        main: &[Guard(7)],
        link: &[Guard(4)],
        main_text: "获得 7 点护盾",
        link_text: "获得 4 点护盾",
    },
    Print {
        name: "摆钟",
        cost: 1,
        main: &[Guard(4)],
        link: &[Dampen(4)],
        main_text: "获得 4 点护盾",
        link_text: "使敌方下次伤害减少 4 点",
    },
    Print {
        name: "反镜",
        cost: 2,
        main: &[Guard(9)],
        link: &[Reflect(4)],
        main_text: "获得 9 点护盾",
        link_text: "获得 4 点反照",
    },
    Print {
        name: "牵线",
        cost: 0,
        main: &[Mark(2)],
        link: &[Hit(2)],
        main_text: "施加 2 点裂痕",
        link_text: "造成 2 点伤害",
    },
    Print {
        name: "上弦",
        cost: 1,
        main: &[Charge(3)],
        link: &[Charge(3)],
        main_text: "获得 3 点蓄力",
        link_text: "获得 3 点蓄力",
    },
    Print {
        name: "孢灯",
        cost: 1,
        main: &[Heal(3)],
        link: &[Guard(3)],
        main_text: "回复 3 点生命",
        link_text: "获得 3 点护盾",
    },
    Print {
        name: "日切",
        cost: 2,
        main: &[Pierce(8, 4)],
        link: &[Hit(4)],
        main_text: "造成 8 点伤害，其中最多 4 点穿透护盾",
        link_text: "造成 4 点伤害",
    },
    Print {
        name: "双信",
        cost: 1,
        main: &[Hit(3), Hit(3)],
        link: &[Mark(3)],
        main_text: "连续造成两次 3 点伤害",
        link_text: "施加 3 点裂痕",
    },
    Print {
        name: "撕页",
        cost: 1,
        main: &[Strip(6), Hit(3)],
        link: &[CutOrGuard],
        main_text: "削去敌方最多 6 点护盾，再造成 3 点伤害",
        link_text: "敌方无护盾时造成 5 点伤害，否则获得 3 点护盾",
    },
    Print {
        name: "釉壳",
        cost: 2,
        main: &[Guard(12)],
        link: &[Patch],
        main_text: "获得 12 点护盾",
        link_text: "护盾至少为 4 时回复 3 点生命，否则获得 4 点护盾",
    },
    Print {
        name: "浮砝",
        cost: 1,
        main: &[Guard(5)],
        link: &[Convert],
        main_text: "获得 5 点护盾",
        link_text: "将至多 4 点护盾转成等量蓄力",
    },
    Print {
        name: "折灯",
        cost: 1,
        main: &[Guard(3), Reflect(2)],
        link: &[Reflect(4)],
        main_text: "获得 3 点护盾和 2 点反照",
        link_text: "获得 4 点反照",
    },
    Print {
        name: "墨涡",
        cost: 0,
        main: &[Dampen(2)],
        link: &[Mark(3)],
        main_text: "使敌方下次伤害减少 2 点",
        link_text: "施加 3 点裂痕",
    },
    Print {
        name: "织机",
        cost: 1,
        main: &[Wind],
        link: &[Weave],
        main_text: "有护盾时获得 4 点蓄力，否则获得 2 点",
        link_text: "有蓄力时获得 4 点护盾，否则获得 2 点",
    },
    Print {
        name: "双籽",
        cost: 2,
        main: &[Heal(4), Hit(4)],
        link: &[Heal(2), Hit(3)],
        main_text: "回复 4 点生命，造成 4 点伤害",
        link_text: "回复 2 点生命，造成 3 点伤害",
    },
];

const DECKS: [[u8; 10]; 3] = [
    [0, 0, 1, 2, 3, 4, 6, 7, 9, 10],
    [0, 1, 3, 4, 5, 8, 11, 12, 13, 14],
    [0, 1, 3, 6, 7, 8, 14, 15, 16, 17],
];
const ENEMIES: [[u8; 10]; 4] = [
    [0, 0, 1, 2, 3, 4, 6, 7, 8, 10],
    [1, 3, 3, 4, 5, 8, 12, 12, 13, 14],
    [0, 1, 4, 6, 7, 10, 11, 15, 16, 17],
    [0, 2, 5, 7, 9, 10, 12, 14, 16, 17],
];
const RIVALS: [&str; 4] = ["剥声人", "拾镜匠", "逆拍客", "无昼织主"];

pub struct CardPrint {
    pub name: String,
    pub cost: u8,
    pub main: String,
    pub link: String,
}

#[frb(sync)]
pub fn duel_catalog() -> Vec<CardPrint> {
    PRINTS
        .iter()
        .map(|p| CardPrint {
            name: p.name.into(),
            cost: p.cost,
            main: p.main_text.into(),
            link: p.link_text.into(),
        })
        .collect()
}

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum DuelPhase {
    Planning,
    Reveal,
    Reward,
    Ended,
}

pub struct DuelView {
    pub solo: bool,
    pub phase: DuelPhase,
    pub stage: u8,
    pub round: u8,
    pub seat: u8,
    pub priority: u8,
    pub rival: String,
    pub hp: Vec<u8>,
    pub max_hp: Vec<u8>,
    pub hand: Vec<u8>,
    pub intent: Vec<i8>,
    pub first_plan: Vec<i8>,
    pub second_plan: Vec<i8>,
    pub deck: Vec<u8>,
    pub rewards: Vec<u8>,
    pub winner: i8,
    pub energy: u8,
}

pub struct BeatResult {
    pub events: Vec<String>,
    pub hp: Vec<u8>,
    pub guard: Vec<u8>,
}

#[derive(Clone)]
struct Combatant {
    hp: u8,
    max_hp: u8,
    guard: u8,
    charge: u8,
    mark: u8,
    dampen: u8,
    reflect: u8,
}

impl Combatant {
    fn new(hp: u8, max_hp: u8) -> Self {
        Self {
            hp,
            max_hp,
            guard: 0,
            charge: 0,
            mark: 0,
            dampen: 0,
            reflect: 0,
        }
    }
}

struct Pile {
    draw: Vec<u8>,
    discard: Vec<u8>,
    hand: Vec<u8>,
}

impl Pile {
    fn empty() -> Self {
        Self {
            draw: Vec::new(),
            discard: Vec::new(),
            hand: Vec::new(),
        }
    }

    fn reset(&mut self, deck: &[u8], rng: &mut u32) {
        self.draw = deck.to_vec();
        self.discard.clear();
        self.hand.clear();
        shuffle(&mut self.draw, rng);
        self.deal(rng);
    }

    fn deal(&mut self, rng: &mut u32) {
        self.discard.append(&mut self.hand);
        for _ in 0..HAND {
            if self.draw.is_empty() {
                std::mem::swap(&mut self.draw, &mut self.discard);
                shuffle(&mut self.draw, rng);
            }
            self.hand.push(self.draw.pop().expect("full deck"));
        }
    }
}

fn random(rng: &mut u32) -> u32 {
    *rng ^= *rng << 13;
    *rng ^= *rng >> 17;
    *rng ^= *rng << 5;
    *rng
}

fn shuffle(values: &mut [u8], rng: &mut u32) {
    for i in (1..values.len()).rev() {
        values.swap(i, random(rng) as usize % (i + 1));
    }
}

type Plan = [i8; BEATS];
type Cards = [Option<u8>; BEATS];

#[frb(opaque)]
pub struct Duel {
    solo: bool,
    stage: usize,
    round: u8,
    phase: DuelPhase,
    rng: u32,
    decks: [[u8; 10]; 2],
    piles: [Pile; 2],
    fighters: [Combatant; 2],
    plans: [Option<Cards>; 2],
    result: Vec<BeatResult>,
    rewards: [u8; 3],
    winner: i8,
}

#[frb(sync)]
pub fn start_duel(solo: bool, first: u8, second: u8, seed: u32) -> Duel {
    let mut duel = Duel {
        solo,
        stage: 0,
        round: 1,
        phase: DuelPhase::Planning,
        rng: if seed == 0 { 0x6c8e_9cf5 } else { seed },
        decks: [DECKS[first as usize % 3], DECKS[second as usize % 3]],
        piles: [Pile::empty(), Pile::empty()],
        fighters: [Combatant::new(42, 42), Combatant::new(42, 42)],
        plans: [None, None],
        result: vec![],
        rewards: [0; 3],
        winner: -1,
    };
    duel.begin_battle(42);
    duel
}

fn signed(cards: &Cards) -> Vec<i8> {
    cards
        .iter()
        .map(|id| id.map_or(EMPTY, |i| i as i8))
        .collect()
}

impl Duel {
    fn rival(&self) -> &'static str {
        if self.solo {
            RIVALS[self.stage]
        } else {
            SEATS[1]
        }
    }

    fn priority(&self) -> usize {
        usize::from((self.round - 1) % 2)
    }

    fn seat(&self) -> usize {
        if self.solo {
            return 0;
        }
        let first = self.priority();
        if self.plans[first].is_none() {
            first
        } else {
            1 - first
        }
    }

    fn begin_battle(&mut self, hp: u8) {
        if self.solo {
            let enemy_hp = [24, 31, 36, 45][self.stage];
            self.fighters = [Combatant::new(hp, 42), Combatant::new(enemy_hp, enemy_hp)];
            self.decks[1] = ENEMIES[self.stage];
        }
        for (i, pile) in self.piles.iter_mut().enumerate() {
            pile.reset(&self.decks[i], &mut self.rng);
        }
        self.round = 1;
        self.begin_round();
    }

    fn begin_round(&mut self) {
        self.phase = DuelPhase::Planning;
        self.plans = [None, None];
        self.result.clear();
        self.winner = -1;
        for fighter in &mut self.fighters {
            *fighter = Combatant::new(fighter.hp, fighter.max_hp);
        }
        if self.solo {
            self.plans[1] = Some(enemy_intent(&self.piles[1].hand, self.stage, self.round));
        }
    }

    #[frb(sync)]
    pub fn view(&self) -> DuelView {
        let seat = self.seat();
        let planning = self.phase == DuelPhase::Planning;
        let revealing = self.phase == DuelPhase::Reveal;
        DuelView {
            solo: self.solo,
            phase: self.phase,
            stage: self.stage as u8,
            round: self.round,
            seat: seat as u8,
            priority: self.priority() as u8,
            rival: self.rival().into(),
            hp: self.fighters.iter().map(|f| f.hp).collect(),
            max_hp: self.fighters.iter().map(|f| f.max_hp).collect(),
            hand: if planning {
                self.piles[seat].hand.clone()
            } else {
                vec![]
            },
            intent: if planning && self.solo {
                signed(&self.plans[1].unwrap())
            } else {
                vec![]
            },
            first_plan: if revealing {
                signed(&self.plans[0].unwrap())
            } else {
                vec![]
            },
            second_plan: if revealing {
                signed(&self.plans[1].unwrap())
            } else {
                vec![]
            },
            deck: if self.phase == DuelPhase::Reward {
                self.decks[0].to_vec()
            } else {
                vec![]
            },
            rewards: if self.phase == DuelPhase::Reward {
                self.rewards.to_vec()
            } else {
                vec![]
            },
            winner: self.winner,
            energy: ENERGY,
        }
    }

    #[frb(sync)]
    pub fn preview_duel(&self, plan: Vec<i8>) -> Vec<BeatResult> {
        if !self.solo || self.phase != DuelPhase::Planning {
            return vec![];
        }
        let Some(cards) = validate(&self.piles[0].hand, &plan) else {
            return vec![];
        };
        resolve(
            &mut self.fighters.clone(),
            [cards, self.plans[1].unwrap()],
            self.priority(),
            [SEATS[0], self.rival()],
        )
    }

    #[frb(sync)]
    pub fn submit(&mut self, seat: u8, plan: Vec<i8>) -> bool {
        let seat = usize::from(seat);
        if self.phase != DuelPhase::Planning || seat != self.seat() {
            return false;
        }
        let Some(cards) = validate(&self.piles[seat].hand, &plan) else {
            return false;
        };
        self.plans[seat] = Some(cards);
        if let [Some(first), Some(second)] = self.plans {
            let priority = self.priority();
            let names = [SEATS[0], self.rival()];
            self.result = resolve(&mut self.fighters, [first, second], priority, names);
            self.winner = match (self.fighters[0].hp, self.fighters[1].hp) {
                (0, 0) => 2,
                (_, 0) => 0,
                (0, _) => 1,
                (a, b) if self.round == LAST_ROUND => match (u16::from(a)
                    * u16::from(self.fighters[1].max_hp))
                .cmp(&(u16::from(b) * u16::from(self.fighters[0].max_hp)))
                {
                    std::cmp::Ordering::Greater => 0,
                    std::cmp::Ordering::Less => 1,
                    std::cmp::Ordering::Equal => 2,
                },
                _ => -1,
            };
            self.phase = DuelPhase::Reveal;
        }
        true
    }

    #[frb(sync)]
    pub fn beats(&self) -> Vec<BeatResult> {
        self.result
            .iter()
            .map(|b| BeatResult {
                events: b.events.clone(),
                hp: b.hp.clone(),
                guard: b.guard.clone(),
            })
            .collect()
    }

    #[frb(sync)]
    pub fn advance(&mut self) -> bool {
        if self.phase != DuelPhase::Reveal {
            return false;
        }
        if self.winner < 0 {
            self.round += 1;
            for pile in &mut self.piles {
                pile.deal(&mut self.rng);
            }
            self.begin_round();
        } else if self.solo && self.winner == 0 && self.stage + 1 < RIVALS.len() {
            let mut candidates: Vec<u8> = (0..PRINTS.len() as u8).collect();
            candidates.retain(|id| self.decks[0].iter().filter(|card| *card == id).count() < 2);
            shuffle(&mut candidates, &mut self.rng);
            self.rewards.copy_from_slice(&candidates[..3]);
            self.phase = DuelPhase::Reward;
        } else {
            self.phase = DuelPhase::Ended;
        }
        true
    }

    #[frb(sync)]
    pub fn rest_or_replace(&mut self, reward: i8, replaced: i8) -> bool {
        if self.phase != DuelPhase::Reward {
            return false;
        }
        let healing = if reward == EMPTY && replaced == EMPTY {
            12
        } else if (0..3).contains(&reward) && (0..10).contains(&replaced) {
            self.decks[0][replaced as usize] = self.rewards[reward as usize];
            6
        } else {
            return false;
        };
        self.stage += 1;
        self.begin_battle((self.fighters[0].hp + healing).min(self.fighters[0].max_hp));
        true
    }
}

fn validate(hand: &[u8], plan: &[i8]) -> Option<Cards> {
    let indices: Plan = plan.try_into().ok()?;
    let mut used = [false; HAND];
    let mut spent = 0;
    let mut cards = [None; BEATS];
    for (beat, index) in indices.into_iter().enumerate() {
        if index == EMPTY {
            continue;
        }
        let i = usize::try_from(index).ok()?;
        let id = *hand.get(i)?;
        if used[i] {
            return None;
        }
        used[i] = true;
        spent += PRINTS[id as usize].cost;
        if spent > ENERGY {
            return None;
        }
        cards[beat] = Some(id);
    }
    Some(cards)
}

fn enemy_intent(hand: &[u8], stage: usize, round: u8) -> Cards {
    const PATTERNS: [[usize; 5]; 5] = [
        [1, 3, 4, 0, 2],
        [0, 2, 4, 1, 3],
        [2, 0, 4, 3, 1],
        [3, 1, 4, 0, 2],
        [4, 2, 0, 1, 3],
    ];
    let pattern = PATTERNS[(usize::from(round - 1) + stage) % PATTERNS.len()];
    let mut ordered = hand.to_vec();
    ordered.sort_by_key(|&id| {
        let card = &PRINTS[id as usize];
        let favors = match stage {
            0 => card.main.iter().any(|e| matches!(e, Hit(_) | Pierce(_, _))),
            1 => card.main.iter().any(|e| matches!(e, Guard(_) | Reflect(_))),
            2 => card.cost < 2,
            _ => card.cost == 2,
        };
        !favors
    });
    let mut remaining = ENERGY;
    let mut cards = [None; BEATS];
    let mut positions = pattern.into_iter();
    for id in ordered {
        let cost = PRINTS[id as usize].cost;
        if cost <= remaining {
            cards[positions.next().unwrap()] = Some(id);
            remaining -= cost;
        }
    }
    cards
}

fn gap_at(plans: &[Cards; 2], seat: usize, beat: usize) -> Option<(u8, u8)> {
    if beat == 0
        || beat + 1 == BEATS
        || plans[seat][beat].is_some()
        || plans[1 - seat][beat].is_none()
    {
        return None;
    }
    Some((plans[seat][beat - 1]?, plans[seat][beat + 1]?))
}

fn resolve(
    fighters: &mut [Combatant; 2],
    plans: [Cards; 2],
    priority: usize,
    names: [&str; 2],
) -> Vec<BeatResult> {
    let mut outcomes = Vec::with_capacity(BEATS);
    for beat in 0..BEATS {
        let mut events = Vec::new();
        for seat in [priority, 1 - priority] {
            if let Some(id) = plans[seat][beat] {
                let gap_seat = 1 - seat;
                let gap = gap_at(&plans, gap_seat, beat);
                if let Some((left, _)) = gap {
                    play(
                        fighters,
                        gap_seat,
                        names[gap_seat],
                        left,
                        Some("前隙"),
                        &mut events,
                    );
                }
                play(fighters, seat, names[seat], id, None, &mut events);
                if let Some((_, right)) = gap {
                    play(
                        fighters,
                        gap_seat,
                        names[gap_seat],
                        right,
                        Some("后隙"),
                        &mut events,
                    );
                }
            }
        }
        outcomes.push(BeatResult {
            events,
            hp: fighters.iter().map(|f| f.hp).collect(),
            guard: fighters.iter().map(|f| f.guard).collect(),
        });
        if fighters.iter().any(|f| f.hp == 0) {
            break;
        }
    }
    outcomes
}

fn play(
    fighters: &mut [Combatant; 2],
    seat: usize,
    name: &str,
    id: u8,
    timing: Option<&str>,
    events: &mut Vec<String>,
) {
    let p = &PRINTS[id as usize];
    let (effects, label) = timing.map_or((p.main, "出牌"), |timing| (p.link, timing));
    let [first, second] = fighters;
    let (own, enemy) = if seat == 0 {
        (first, second)
    } else {
        (second, first)
    };
    let report = effects
        .iter()
        .map(|&e| apply(own, enemy, e))
        .collect::<Vec<_>>()
        .join("，");
    events.push(format!("{name} · {label} · {}：{report}", p.name));
}

fn apply(own: &mut Combatant, enemy: &mut Combatant, effect: Effect) -> String {
    match effect {
        Hit(n) => damage(own, enemy, n, 0),
        Pierce(n, pierce) => damage(own, enemy, n, pierce),
        Guard(n) => {
            own.guard += n;
            format!("护盾 +{n}")
        }
        Heal(n) => {
            let healed = if own.hp == 0 {
                0
            } else {
                n.min(own.max_hp - own.hp)
            };
            own.hp += healed;
            format!("生命 +{healed}")
        }
        Charge(n) => {
            own.charge += n;
            format!("蓄力 +{n}")
        }
        Mark(n) => {
            enemy.mark += n;
            format!("敌方裂痕 +{n}")
        }
        Dampen(n) => {
            enemy.dampen += n;
            format!("敌方下次伤害 −{}", enemy.dampen)
        }
        Reflect(n) => {
            own.reflect += n;
            format!("反照 +{n}")
        }
        Strip(n) => {
            let stripped = n.min(enemy.guard);
            enemy.guard -= stripped;
            format!("削盾 {stripped}")
        }
        CutOrGuard => apply(own, enemy, if enemy.guard == 0 { Hit(5) } else { Guard(3) }),
        Patch => apply(own, enemy, if own.guard >= 4 { Heal(3) } else { Guard(4) }),
        Convert => {
            let converted = 4.min(own.guard);
            own.guard -= converted;
            own.charge += converted;
            format!("护盾 −{converted}，蓄力 +{converted}")
        }
        Wind => apply(own, enemy, Charge(if own.guard > 0 { 4 } else { 2 })),
        Weave => apply(own, enemy, Guard(if own.charge > 0 { 4 } else { 2 })),
    }
}

fn damage(own: &mut Combatant, enemy: &mut Combatant, base: u8, pierce: u8) -> String {
    let total = (base + std::mem::take(&mut own.charge) + std::mem::take(&mut enemy.mark))
        .saturating_sub(std::mem::take(&mut own.dampen));
    let blocked = enemy.guard.min(total.saturating_sub(pierce));
    enemy.guard -= blocked;
    let lost = (total - blocked).min(enemy.hp);
    enemy.hp -= lost;
    let reflected = if total > 0 {
        std::mem::take(&mut enemy.reflect).min(own.hp)
    } else {
        0
    };
    own.hp -= reflected;
    if reflected == 0 {
        format!("敌方生命 −{lost}，护盾 −{blocked}")
    } else {
        format!("敌方生命 −{lost}，护盾 −{blocked}，反照 −{reflected} 生命")
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_gap_brackets_the_opponents_card_and_the_right_card_still_plays() {
        let mut fighters = [Combatant::new(40, 40), Combatant::new(40, 40)];
        let tracks = [
            [Some(4), None, Some(0), None, None],
            [None, Some(2), None, None, None],
        ];
        let results = resolve(&mut fighters, tracks, 1, SEATS);
        let events = &results[1].events;
        assert!(events[0].contains("前隙 · 摆钟"));
        assert!(events[1].contains("出牌 · 沉槌"));
        assert!(events[2].contains("后隙 · 断弦"));
        assert_eq!(results[1].hp, [38, 37]);
        assert_eq!(results[2].hp, [38, 32]);
        let mut occupied = tracks;
        occupied[0][1] = Some(6);
        assert_eq!(gap_at(&occupied, 0, 1), None);
        occupied[0][1] = None;
        occupied[1][1] = None;
        assert_eq!(gap_at(&occupied, 0, 1), None);
    }

    #[test]
    fn local_lock_is_private_and_illegal_requests_do_not_advance() {
        let mut duel = start_duel(false, 1, 2, 147);
        let before = duel.view();
        assert!(!duel.submit(1, vec![-1; 5]));
        assert!(!duel.submit(0, vec![0, 0, -1, -1, -1]));
        assert!(!duel.submit(0, vec![5, -1, -1, -1, -1]));
        assert!(!duel.submit(0, vec![0; 4]));
        assert_eq!(duel.view().hand, before.hand);
        assert!(duel.submit(0, vec![0, -1, -1, -1, -1]));
        let hidden = duel.view();
        assert_eq!(hidden.seat, 1);
        assert!(hidden.first_plan.is_empty() && hidden.second_plan.is_empty());
        assert!(duel.beats().is_empty());
        assert!(duel.submit(1, vec![-1, 0, -1, -1, -1]));
        let revealed = duel.view();
        assert_eq!(revealed.first_plan[0], before.hand[0] as i8);
        assert_eq!(revealed.second_plan[1], hidden.hand[0] as i8);
        assert!(duel.advance());
        assert_eq!(duel.view().priority, 1);
        assert_eq!(duel.view().seat, 1);
    }

    #[test]
    fn priority_changes_whether_same_beat_guard_blocks_and_round_limit_ends_a_tie() {
        let tracks = [
            [Some(0), None, None, None, None],
            [Some(3), None, None, None, None],
        ];
        let fighters = [Combatant::new(42, 42), Combatant::new(42, 42)];
        assert_eq!(
            resolve(&mut fighters.clone(), tracks, 0, SEATS)[0].hp,
            [42, 37]
        );
        assert_eq!(
            resolve(&mut fighters.clone(), tracks, 1, SEATS)[0].hp,
            [42, 42]
        );

        let mut duel = start_duel(false, 0, 0, 42);
        for round in 1..=LAST_ROUND {
            let first = duel.view().priority;
            assert!(duel.submit(first, vec![EMPTY; BEATS]));
            assert!(duel.submit(1 - first, vec![EMPTY; BEATS]));
            assert_eq!(duel.view().round, round);
            assert!(duel.advance());
        }
        assert!(duel.phase == DuelPhase::Ended);
        assert_eq!(duel.view().winner, 2);
    }

    #[test]
    fn all_prints_execute_both_effects_and_reachable_values_are_bounded() {
        for (id, print) in PRINTS.iter().enumerate() {
            let mut fighters = [Combatant::new(29, 40), Combatant::new(25, 40)];
            fighters[0].guard = 3;
            fighters[1].guard = 3;
            let mut events = Vec::new();
            play(&mut fighters, 0, SEATS[0], id as u8, None, &mut events);
            play(
                &mut fighters,
                0,
                SEATS[0],
                id as u8,
                Some("前隙"),
                &mut events,
            );
            assert!(events.iter().all(|e| e.contains(print.name)));
            assert!(fighters.iter().all(|f| f.hp <= f.max_hp));
        }
    }

    fn plans(hand: &[u8], beat: usize, budget: u8, plan: &mut Plan, all: &mut Vec<Plan>) {
        if beat == BEATS {
            all.push(*plan);
            return;
        }
        plan[beat] = EMPTY;
        plans(hand, beat + 1, budget, plan, all);
        for (i, &id) in hand.iter().enumerate() {
            let cost = PRINTS[id as usize].cost;
            if cost <= budget && !plan[..beat].contains(&(i as i8)) {
                plan[beat] = i as i8;
                plans(hand, beat + 1, budget - cost, plan, all);
            }
        }
    }

    #[test]
    fn a_seeded_expedition_can_win_all_four_battles_and_apply_a_reward() {
        let mut duel = start_duel(true, 0, 0, 42);
        for stage in 0..4 {
            loop {
                let mut options = vec![];
                plans(
                    &duel.view().hand,
                    0,
                    ENERGY,
                    &mut [EMPTY; BEATS],
                    &mut options,
                );
                let plan = options
                    .into_iter()
                    .max_by_key(|p| {
                        let results = duel.preview_duel(p.to_vec());
                        let end = &results.last().unwrap().hp;
                        if end[0] == 0 {
                            return -1000;
                        }
                        if end[1] == 0 {
                            return 500 + i32::from(end[0]);
                        }
                        2 * i32::from(end[0]) - 3 * i32::from(end[1])
                    })
                    .unwrap();
                let preview = duel.preview_duel(plan.to_vec());
                assert!(duel.submit(0, plan.to_vec()));
                assert_eq!(duel.view().hp, preview.last().unwrap().hp);
                assert!(duel.advance());
                if duel.phase != DuelPhase::Planning {
                    break;
                }
            }
            assert_eq!(duel.winner, 0, "battle {stage}");
            if stage < 3 {
                assert_eq!(duel.view().rewards.len(), 3);
                assert!(!duel.rest_or_replace(3, 0));
                let new_card = duel.rewards[0];
                assert!(duel.rest_or_replace(0, 0));
                assert_eq!(duel.decks[0][0], new_card);
            }
        }
        assert!(duel.phase == DuelPhase::Ended);
    }
}
