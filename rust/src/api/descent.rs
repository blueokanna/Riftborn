use flutter_rust_bridge::frb;

mod catalog;
mod endless;
use catalog::{cards, enemy, RELICS};
use endless::{Site, ENDLESS_DECK_LIMIT};

const LANES: u8 = 3;
const ROWS: u8 = 4;
const GROUND: u8 = LANES * ROWS;
const NEVER: u8 = 255;
const MAX_HP: u8 = 36;
const MAX_HAND: usize = 5;

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum DescentPhase {
    Route,
    Fight,
    Draft,
    Relic,
    Camp,
    Won,
    Lost,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum DescentNode {
    Patrol,
    Elite,
    Vault,
    Camp,
    Warden,
}

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum DescentCommand {
    Travel,
    Play,
    Pass,
    Draft,
    Relic,
    Heal,
    Temper,
    Remove,
    Hold,
    Echo,
    Overload,
}

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum DescentEcho {
    Sweep,
    Break,
    Ward,
}

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum DescentTarget {
    Empty,
    Enemy,
    Lane,
    SelfTarget,
}

#[derive(Clone)]
pub struct DescentCard {
    pub name: String,
    pub cost: u8,
    pub text: String,
    pub tempered: String,
    pub art: u8,
    pub target: DescentTarget,
    pub school: u8,
}

#[derive(Clone)]
pub struct DescentRelic {
    pub name: String,
    pub text: String,
}

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum DescentIntent {
    March,
    Attack,
    Fortify,
    Summon,
    Sweep,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum DescentTerrain {
    Plain,
    Furnace,
    Current,
    Crystal,
}

#[derive(Clone)]
pub struct DescentEnemy {
    pub id: u8,
    pub kind: u8,
    pub name: String,
    pub cell: u8,
    pub hp: u8,
    pub max_hp: u8,
    pub guard: u8,
    pub intent: DescentIntent,
    pub power: u8,
    pub reach: u8,
    pub staggered: bool,
    pub exposed: bool,
}

#[derive(Clone)]
pub struct DescentStep {
    pub id: u8,
    pub from: u8,
    pub to: u8,
    pub warp: bool,
}

#[derive(Clone)]
pub struct DescentView {
    pub phase: DescentPhase,
    pub seed: u32,
    pub kit: u8,
    pub revision: u32,
    pub sector: u32,
    pub row: u8,
    pub route: Vec<DescentNode>,
    pub route_names: Vec<String>,
    pub path: Vec<u8>,
    pub deck: Vec<u8>,
    pub hand: Vec<u8>,
    pub draft: Vec<u8>,
    pub relics: Vec<u8>,
    pub hp: u8,
    pub max_hp: u8,
    pub guard: u8,
    pub energy: u8,
    pub round: u8,
    pub draw: u8,
    pub discard: u8,
    pub hold: u8,
    pub gate_a: u8,
    pub gate_b: u8,
    pub vents: Vec<u8>,
    pub terrain: DescentTerrain,
    pub charge: u8,
    pub refund: bool,
    pub echo: DescentEcho,
    pub echo_enemy: u8,
    pub echo_cell: u8,
    pub echo_spent: bool,
    pub echo_uses: u32,
    pub enemies: Vec<DescentEnemy>,
    pub steps: Vec<DescentStep>,
    pub events: Vec<String>,
    pub wave: String,
    pub wins: u32,
}

pub struct DescentCheckpoint {
    pub sector: u32,
    pub hp: u8,
    pub deck: Vec<u8>,
    pub relics: Vec<u8>,
    pub wins: u32,
    pub echo_uses: u32,
}

#[frb(sync)]
pub fn new_endless_descent(seed: u32, kit: u8, echo: DescentEcho) -> Descent {
    let mut game = new_descent_with_echo(seed, kit, echo);
    game.open_sector(1);
    game
}

#[frb(sync)]
pub fn restore_endless_descent(
    seed: u32,
    kit: u8,
    echo: DescentEcho,
    checkpoint: DescentCheckpoint,
) -> Option<Descent> {
    endless::restore(seed, kit, echo, checkpoint)
}

#[frb(sync)]
pub fn descent_cards() -> Vec<DescentCard> {
    cards()
}

#[frb(sync)]
pub fn descent_relics() -> Vec<DescentRelic> {
    RELICS
        .iter()
        .map(|&(name, text)| DescentRelic {
            name: name.into(),
            text: text.into(),
        })
        .collect()
}

#[frb(opaque)]
#[derive(Clone)]
pub struct Descent {
    view: DescentView,
    rng: u32,
    draw: Vec<u8>,
    discard: Vec<u8>,
    next_enemy: u8,
    sites: Vec<Site>,
}

#[frb(sync)]
pub fn new_descent(seed: u32, kit: u8) -> Descent {
    new_descent_with_echo(seed, kit, DescentEcho::Sweep)
}

#[frb(sync)]
pub fn new_descent_with_echo(seed: u32, kit: u8, echo: DescentEcho) -> Descent {
    let kit = kit.min(1);
    let deck = if kit == 0 {
        vec![0, 0, 1, 1, 2, 3, 4, 5, 6, 7]
    } else {
        vec![0, 0, 1, 3, 4, 4, 6, 8, 9, 10]
    };
    let mut game = Descent {
        view: DescentView {
            phase: DescentPhase::Route,
            seed,
            kit,
            revision: 0,
            sector: 0,
            row: 0,
            route: Vec::new(),
            route_names: Vec::new(),
            path: Vec::new(),
            deck,
            hand: Vec::new(),
            draft: Vec::new(),
            relics: Vec::new(),
            hp: MAX_HP,
            max_hp: MAX_HP,
            guard: 0,
            energy: 0,
            round: 0,
            draw: 0,
            discard: 0,
            hold: NEVER,
            gate_a: NEVER,
            gate_b: NEVER,
            vents: Vec::new(),
            terrain: DescentTerrain::Plain,
            charge: 0,
            refund: false,
            echo,
            echo_enemy: NEVER,
            echo_cell: NEVER,
            echo_spent: false,
            echo_uses: 0,
            enemies: Vec::new(),
            steps: Vec::new(),
            events: Vec::new(),
            wave: String::new(),
            wins: 0,
        },
        rng: seed.max(1),
        draw: Vec::new(),
        discard: Vec::new(),
        next_enemy: 0,
        sites: Vec::new(),
    };
    use DescentNode::*;
    for (depth, mut row) in [
        [Patrol, Patrol, Patrol],
        [Patrol, Elite, Vault],
        [Camp, Patrol, Elite],
        [Patrol, Patrol, Elite],
        [Elite, Patrol, Elite],
        [Camp, Vault, Camp],
        [Warden, Warden, Warden],
    ]
    .into_iter()
    .enumerate()
    {
        game.shuffle(&mut row);
        game.view
            .route_names
            .extend(row.iter().enumerate().map(|(lane, &node)| match node {
                Vault => "封存库".into(),
                Camp => "维修台".into(),
                _ => encounter(depth as u8, node, lane as u8).0.into(),
            }));
        game.view.route.extend(row);
    }
    game
}

#[frb(sync)]
pub fn new_descent_drill(drill: u8) -> Descent {
    let echo = if drill == 2 {
        DescentEcho::Ward
    } else {
        DescentEcho::Sweep
    };
    let mut game = new_descent_with_echo(42, 0, echo);
    game.apply(DescentCommand::Travel, 1, NEVER);
    let (name, a, b, card, hound, gunner) = match drill {
        1 => ("横波双击", 1, 8, 1, (4, 7), (7, 3)),
        2 => ("壁垒挡击", 4, 8, 4, (1, 9), (0, 10)),
        3 => ("裂门对撞", 1, 8, 1, (4, 5), (8, 3)),
        _ => return game,
    };

    game.view.wave = name.into();
    game.view.gate_a = a;
    game.view.gate_b = b;
    game.view.enemies.clear();
    game.next_enemy = 0;
    for (kind, (cell, hp)) in [(0, hound), (1, gunner)] {
        game.spawn(kind, cell, 0);
        game.view.enemies.last_mut().expect("spawned enemy").hp = hp;
    }
    game.view.hand = vec![card];
    game.draw = game.view.deck.clone();
    let draw_index = game
        .draw
        .iter()
        .position(|&id| id == card)
        .expect("drill card");
    game.draw.remove(draw_index);
    game.view.round = 0;
    game.start_round();
    game.draw.extend(game.view.hand.drain(1..));
    game.view.energy = 2;
    game
}

fn encounter(depth: u8, node: DescentNode, lane: u8) -> (&'static str, &'static [(u8, u8)]) {
    match (depth, node, lane) {
        (0, _, 0) => ("断栈伏击", &[(0, 4), (1, 10)]),
        (0, _, 1) => ("采场追猎", &[(0, 4), (1, 11)]),
        (0, _, _) => ("灯下巡逻", &[(0, 4), (1, 9)]),
        (_, DescentNode::Warden, _) => ("无面督工", &[(5, 7), (1, 9), (0, 5)]),
        (1, DescentNode::Elite, _) => ("铁钟护送队", &[(2, 4), (1, 9), (0, 8)]),
        (3, DescentNode::Elite, _) => ("炉闸警卫", &[(2, 4), (4, 7), (1, 10), (0, 6)]),
        (_, DescentNode::Elite, 0) => ("覆面祭队", &[(3, 10), (2, 5), (1, 6)]),
        (_, DescentNode::Elite, 2) => ("双钳夹击", &[(4, 3), (4, 8), (1, 11)]),
        (_, DescentNode::Elite, _) => ("列阵盾墙", &[(2, 3), (2, 5), (3, 10)]),
        (4, _, _) => ("炉心回廊", &[(2, 3), (1, 6), (3, 11)]),
        (3, _, 0) => ("左炉传送带", &[(4, 6), (0, 7), (4, 8)]),
        (3, _, _) => ("高压排气室", &[(2, 8), (0, 5), (1, 11)]),
        (_, _, 0) => ("弃置升降井", &[(4, 4), (0, 6), (1, 11)]),
        (_, _, 1) => ("红炉岗哨", &[(2, 7), (0, 4), (0, 8)]),
        (_, _, _) => ("饲育工棚", &[(3, 10), (0, 3), (1, 8)]),
    }
}

impl Descent {
    #[frb(sync)]
    pub fn snapshot(&self) -> DescentView {
        let mut view = self.view.clone();
        view.draw = self.draw.len() as u8;
        view.discard = self.discard.len() as u8;
        view
    }

    #[frb(sync)]
    pub fn targets(&self, slot: u8) -> Vec<u8> {
        if self.view.phase != DescentPhase::Fight {
            return vec![];
        }
        let Some(card) = self.view.hand.get(usize::from(slot)) else {
            return vec![];
        };
        let spec = catalog::spec(*card);
        if spec.cost > self.view.energy {
            return vec![];
        }
        match spec.target {
            DescentTarget::Enemy => self.view.enemies.iter().map(|enemy| enemy.cell).collect(),
            DescentTarget::Lane => (0..GROUND).collect(),
            DescentTarget::SelfTarget => vec![NEVER],
            DescentTarget::Empty => (0..GROUND)
                .filter(|&cell| {
                    self.occupant(cell).is_none()
                        && cell != self.view.gate_a
                        && cell != self.view.gate_b
                })
                .collect(),
        }
    }

    #[frb(sync)]
    pub fn preview(
        &self,
        command: DescentCommand,
        argument: u8,
        target: u8,
    ) -> Option<DescentView> {
        let mut copy = self.clone();
        copy.apply(command, argument, target)
            .then(|| copy.snapshot())
    }

    #[frb(sync)]
    pub fn preview_response(
        &self,
        command: DescentCommand,
        argument: u8,
        target: u8,
    ) -> Option<DescentView> {
        if !matches!(
            command,
            DescentCommand::Play | DescentCommand::Echo | DescentCommand::Overload
        ) {
            return None;
        }
        let mut copy = self.clone();
        if !copy.apply(command, argument, target) {
            return None;
        }
        if copy.view.phase == DescentPhase::Fight {
            copy.apply(DescentCommand::Pass, NEVER, NEVER);
        }
        Some(copy.snapshot())
    }

    #[frb(sync)]
    pub fn apply(&mut self, command: DescentCommand, argument: u8, target: u8) -> bool {
        use DescentCommand as Action;
        use DescentPhase as Phase;
        let allowed = match (self.view.phase, command) {
            (Phase::Route, Action::Travel) => {
                argument < LANES
                    && if self.view.route[usize::from(self.view.row * LANES + 1)]
                        == DescentNode::Warden
                    {
                        argument == 1
                    } else {
                        self.view
                            .path
                            .last()
                            .is_none_or(|last| last.abs_diff(argument) <= 1)
                    }
            }
            (Phase::Fight, Action::Play) => self.targets(argument).contains(&target),
            (Phase::Fight, Action::Pass) => true,
            (Phase::Fight, Action::Echo) => {
                self.view.energy > 0
                    && !self.view.echo_spent
                    && self.find(self.view.echo_enemy).is_some()
            }
            (Phase::Fight, Action::Overload) => {
                self.view.sector != 0
                    && self.view.charge == 2
                    && self.view.gate_b != NEVER
                    && self
                        .view
                        .enemies
                        .iter()
                        .any(|enemy| self.in_blast(enemy.cell))
            }
            (Phase::Fight, Action::Hold) => {
                argument == NEVER || usize::from(argument) < self.view.hand.len()
            }
            (Phase::Draft, Action::Draft) => {
                argument == NEVER
                    || (usize::from(argument) < self.view.draft.len()
                        && (self.view.sector == 0
                            || self.view.deck.len() < ENDLESS_DECK_LIMIT
                            || usize::from(target) < self.view.deck.len()))
            }
            (Phase::Relic, Action::Relic) => usize::from(argument) < self.view.draft.len(),
            (Phase::Camp, Action::Heal) => true,
            (Phase::Camp, Action::Temper) => self
                .view
                .deck
                .get(usize::from(argument))
                .is_some_and(|card| *card < 128),
            (Phase::Camp, Action::Remove) => {
                self.view.deck.len() > 7 && usize::from(argument) < self.view.deck.len()
            }
            _ => false,
        };
        if !allowed || (self.view.sector == 0 && self.view.revision == u16::MAX.into()) {
            return false;
        }
        self.view.events.clear();
        self.view.steps.clear();
        match command {
            Action::Travel => self.travel(argument),
            Action::Play => self.play(argument, target),
            Action::Pass => self.enemy_turn(),
            Action::Echo => self.echo(),
            Action::Overload => self.overload(),
            Action::Hold => {
                self.view.hold = if self.view.hold == argument {
                    NEVER
                } else {
                    argument
                }
            }
            Action::Draft => {
                if argument != NEVER {
                    let card = self.view.draft[usize::from(argument)];
                    if self.view.sector != 0 && self.view.deck.len() == ENDLESS_DECK_LIMIT {
                        self.view.deck[usize::from(target)] = card;
                    } else {
                        self.view.deck.push(card);
                    }
                }
                if matches!(
                    self.current_node(),
                    DescentNode::Elite | DescentNode::Warden
                ) && self.offer_relics()
                {
                    self.view.phase = Phase::Relic;
                } else {
                    self.leave_node();
                }
            }
            Action::Relic => {
                let relic = self.view.draft[usize::from(argument)];
                self.view.relics.push(relic);
                if relic == 4 {
                    self.view.max_hp += 6;
                    self.view.hp += 6;
                }
                self.leave_node();
            }
            Action::Heal => {
                self.view.hp = (self.view.hp + 12).min(self.view.max_hp);
                self.leave_node();
            }
            Action::Temper => {
                self.view.deck[usize::from(argument)] |= 128;
                self.leave_node();
            }
            Action::Remove => {
                self.view.deck.remove(usize::from(argument));
                self.leave_node();
            }
        }
        self.view.revision = self.view.revision.wrapping_add(1);
        true
    }
}

impl Descent {
    fn random(&mut self, range: usize) -> usize {
        self.rng ^= self.rng << 13;
        self.rng ^= self.rng >> 17;
        self.rng ^= self.rng << 5;
        self.rng as usize % range
    }

    fn shuffle<T>(&mut self, list: &mut [T]) {
        for index in (1..list.len()).rev() {
            list.swap(index, self.random(index + 1));
        }
    }

    fn note(&mut self, text: impl Into<String>) {
        self.view.events.push(text.into());
    }

    fn current_node(&self) -> DescentNode {
        let lane = *self.view.path.last().expect("active node");
        self.view.route[usize::from(self.view.row * LANES + lane)]
    }

    fn leave_node(&mut self) {
        if self.view.sector != 0 && self.current_node() == DescentNode::Warden {
            self.view.hp = (self.view.hp + 12).min(self.view.max_hp);
            self.open_sector(self.view.sector.saturating_add(1));
            return;
        }
        self.view.row += 1;
        self.view.phase = DescentPhase::Route;
        self.view.draft.clear();
    }

    fn offer_relics(&mut self) -> bool {
        let mut available: Vec<_> = (0..RELICS.len() as u8)
            .filter(|r| !self.view.relics.contains(r))
            .collect();
        self.shuffle(&mut available);
        available.truncate(3);
        self.view.draft = available;
        !self.view.draft.is_empty()
    }

    fn travel(&mut self, lane: u8) {
        self.view.path.push(lane);
        match self.current_node() {
            DescentNode::Camp => self.view.phase = DescentPhase::Camp,
            DescentNode::Vault => {
                if self.offer_relics() {
                    self.view.phase = DescentPhase::Relic;
                } else {
                    self.view.hp = (self.view.hp + 5).min(self.view.max_hp);
                    self.leave_node();
                }
            }
            node => self.battle(node, lane),
        }
    }

    fn has(&self, relic: u8) -> bool {
        self.view.relics.contains(&relic)
    }

    fn battle(&mut self, node: DescentNode, lane: u8) {
        self.view.phase = DescentPhase::Fight;
        self.view.enemies.clear();
        self.view.hand.clear();
        self.view.guard = 0;
        self.view.charge = 0;
        self.view.gate_a = NEVER;
        self.view.gate_b = NEVER;
        self.view.hold = NEVER;
        self.view.round = 0;
        self.next_enemy = 0;
        self.discard.clear();
        let mut draw = self.view.deck.clone();
        self.shuffle(&mut draw);
        if self.view.sector == 0 {
            let (name, formation) = encounter(self.view.row, node, lane);
            self.view.wave = name.into();
            for &(kind, cell) in formation {
                self.spawn(kind, cell, self.view.row / 2);
            }
        } else {
            self.spawn_site(lane);
        }
        if self.view.row == 0 && self.view.sector <= 1 {
            // Guaranteed tools for learning to route the first charge.
            for id in [0, 0, 1, 4] {
                let index = draw
                    .iter()
                    .position(|&card| card == id)
                    .expect("opening card");
                self.view.hand.push(draw.remove(index));
            }
        }
        self.draw = draw;
        self.start_round();
    }

    fn spawn(&mut self, kind: u8, cell: u8, bonus: u8) {
        let hp = catalog::ENEMY_HP[usize::from(kind)] + bonus;
        self.view.enemies.push(DescentEnemy {
            id: self.next_enemy,
            kind,
            name: enemy(kind).into(),
            cell,
            hp,
            max_hp: hp,
            guard: 0,
            intent: DescentIntent::March,
            power: 0,
            reach: 0,
            staggered: false,
            exposed: false,
        });
        self.next_enemy += 1;
    }

    fn occupant(&self, cell: u8) -> Option<u8> {
        self.view
            .enemies
            .iter()
            .find(|e| e.hp > 0 && e.cell == cell)
            .map(|e| e.id)
    }

    fn find(&self, id: u8) -> Option<&DescentEnemy> {
        self.view.enemies.iter().find(|e| e.id == id && e.hp > 0)
    }

    fn find_mut(&mut self, id: u8) -> Option<&mut DescentEnemy> {
        self.view
            .enemies
            .iter_mut()
            .find(|e| e.id == id && e.hp > 0)
    }

    fn deal(&mut self, id: u8, amount: u8, cause: &str) {
        let Some(target) = self.find_mut(id) else {
            return;
        };
        let blocked = amount.min(target.guard);
        target.guard -= blocked;
        let loss = (amount - blocked).min(target.hp);
        target.hp -= loss;
        let dead = target.hp == 0;
        let name = target.name.as_str();
        let message = if loss == 0 {
            format!("{cause} · {name}挡下 {blocked}")
        } else if dead {
            format!("{cause} · {name}倒下")
        } else {
            format!("{cause} · {name} −{loss}")
        };
        self.note(message);
    }

    fn flux(&mut self, id: u8, cell: u8, player_turn: bool) -> bool {
        let (a, b) = (self.view.gate_a, self.view.gate_b);
        if b == NEVER || (cell != a && cell != b) {
            return false;
        }
        let exit = if cell == a { b } else { a };
        let damage = if self.has(1) { 4 } else { 2 };
        if let Some(other) = self.occupant(exit) {
            self.deal(other, damage + 1, "裂门对撞");
            self.deal(id, damage + 1, "裂门对撞");
        } else {
            self.move_enemy(id, exit, true);
            self.deal(id, damage, "穿越裂门");
            if player_turn
                && !self.view.echo_spent
                && self.view.echo_enemy == NEVER
                && self.find(id).is_some()
            {
                self.view.echo_enemy = id;
                self.view.echo_cell = cell;
            }
        }
        if let Some(target) = self.find_mut(id) {
            target.exposed = true;
        }
        if player_turn && self.view.sector != 0 && self.view.charge < 2 {
            self.view.charge += 1;
            self.note(format!("裂门过载 · 蓄能 {}/2", self.view.charge));
        }
        if player_turn && !self.view.refund {
            self.view.refund = true;
            self.view.energy += 1;
            self.note("导流 · +1 能量");
            if self.has(5) {
                self.draw(1);
                self.note("脉冲线圈 · 抽 1 张牌");
            }
        }
        true
    }

    fn echo(&mut self) {
        let (id, entry) = (self.view.echo_enemy, self.view.echo_cell);
        self.view.energy -= 1;
        self.view.echo_uses = self.view.echo_uses.saturating_add(1);
        self.view.echo_spent = true;
        self.view.echo_enemy = NEVER;
        self.view.echo_cell = NEVER;
        let blocked = self.occupant(entry).filter(|&other| other != id);
        if let Some(other) = blocked {
            if self.view.echo == DescentEcho::Break {
                self.strip_guard(id);
                self.strip_guard(other);
            }
            self.deal(id, 4, "折返对撞");
            self.deal(other, 4, "折返对撞");
        } else {
            if self.find(id).is_some_and(|enemy| enemy.cell != entry) {
                self.move_enemy(id, entry, true);
            }
            match self.view.echo {
                DescentEcho::Sweep => {
                    for target in self.lane_targets(entry % LANES) {
                        self.deal(target, 3, "折返横波");
                    }
                }
                DescentEcho::Break => {
                    self.strip_guard(id);
                    self.deal(id, 4, "折返碎甲");
                }
                DescentEcho::Ward => self.deal(id, 2, "折返壁垒"),
            }
        }
        if self.view.echo == DescentEcho::Ward {
            self.block(5);
        }
        self.clean_up();
    }

    fn strip_guard(&mut self, id: u8) -> u8 {
        self.find_mut(id)
            .map_or(0, |enemy| std::mem::take(&mut enemy.guard))
    }

    fn slide(&mut self, id: u8, step: i8, distance: u8, player_turn: bool) {
        let mut transported = false;
        for remaining in (1..=distance).rev() {
            let Some(current) = self.find(id) else {
                break;
            };
            let next = i16::from(current.cell) + i16::from(step) * i16::from(LANES);
            if !(0..i16::from(GROUND)).contains(&next) {
                if player_turn {
                    self.deal(id, remaining + 1, "撞壁");
                }
                break;
            }
            let next = next as u8;
            if let Some(other) = self.occupant(next) {
                if player_turn {
                    self.deal(id, remaining + 1, "撞上敌人");
                    self.deal(other, remaining + 1, "被撞击");
                }
                break;
            }
            self.move_enemy(id, next, false);
            if !transported {
                transported = self.flux(id, next, player_turn);
            }
        }
    }

    fn move_enemy(&mut self, id: u8, to: u8, warp: bool) {
        if let Some(enemy) = self.find_mut(id) {
            let from = enemy.cell;
            enemy.cell = to;
            self.view.steps.push(DescentStep { id, from, to, warp });
        }
    }

    fn open(&mut self, cell: u8) {
        if self.view.gate_a == NEVER {
            self.view.gate_a = cell;
            self.note("裂门 · 已刻下第一端");
        } else {
            if self.view.gate_b != NEVER {
                self.view.gate_a = self.view.gate_b;
            }
            self.view.gate_b = cell;
            self.note("裂门 · 两端已连通");
        }
    }

    fn block(&mut self, amount: u8) {
        self.view.guard += amount;
        self.note(format!("护甲 +{amount}"));
    }

    fn draw(&mut self, count: usize) {
        for _ in 0..count {
            if self.view.hand.len() >= 8 {
                break;
            }
            if self.draw.is_empty() {
                let mut cards = std::mem::take(&mut self.discard);
                self.shuffle(&mut cards);
                self.draw = cards;
            }
            if let Some(card) = self.draw.pop() {
                self.view.hand.push(card);
            }
        }
    }

    fn play(&mut self, slot: u8, target: u8) {
        let card = self.view.hand.remove(usize::from(slot));
        let bonus = u8::from(card >= 128);
        let name = catalog::spec(card).name;
        self.view.energy -= catalog::spec(card).cost;
        if self.view.hold == slot {
            self.view.hold = NEVER;
        } else if self.view.hold != NEVER && self.view.hold > slot {
            self.view.hold -= 1;
        }
        let id = self.occupant(target).unwrap_or(NEVER);
        let lane = || target % LANES;
        match card & 127 {
            0 => {
                self.open(target);
                if bonus != 0 {
                    self.block(3);
                }
            }
            1 => {
                self.deal(id, 2 + bonus * 2, name);
                self.slide(id, -1, 1, true);
            }
            2 => {
                self.deal(id, 4 + bonus * 2, name);
                self.slide(id, 1, 2, true);
            }
            3 => self.block(6 + bonus * 3),
            4 => {
                self.deal(id, 3 + bonus * 2, name);
                self.slide(id, 1, 1, true);
            }
            5 => {
                self.deal(id, 2 + bonus * 2, name);
                self.draw(1);
            }
            6 => {
                for id in self.lane_targets(lane()) {
                    self.deal(id, 3 + bonus * 2, name);
                }
            }
            7 => {
                self.deal(id, 1 + bonus * 2, name);
                self.stagger(id);
            }
            8 => {
                self.open(target);
                self.block(4 + bonus * 3);
            }
            9 => {
                self.deal(id, 2 + bonus * 2, name);
                self.slide(id, -1, 2, true);
            }
            10 => {
                for id in self.lane_targets(lane()) {
                    self.deal(id, 1 + bonus * 2, name);
                    self.slide(id, 1, 1, true);
                }
            }
            11 => {
                let exposed = self.find(id).is_some_and(|e| e.exposed);
                self.deal(id, 4 + bonus * 3 + if exposed { 5 } else { 0 }, name);
            }
            12 => {
                let guard = self.strip_guard(id);
                self.deal(id, 3 + bonus * 2 + guard / 2, name);
            }
            13 => {
                self.block(3 + bonus * 2);
                self.draw(2);
            }
            14 => {
                self.deal(id, 1 + bonus * 2, name);
                self.slide(id, 1, 3, true);
            }
            15 => {
                self.block(4 + bonus * 2);
                if self.view.refund {
                    self.view.energy += 1;
                    self.note("回流 · +1 能量");
                }
            }
            16 => {
                self.deal(id, 5 + bonus * 2, name);
                self.slide(id, -1, 1, true);
                self.stagger(id);
            }
            17 => {
                self.open(target);
                if self.view.gate_b != NEVER {
                    let around: Vec<_> = self
                        .view
                        .enemies
                        .iter()
                        .filter(|e| e.cell.abs_diff(target) == LANES)
                        .map(|e| e.id)
                        .collect();
                    for id in around {
                        self.deal(id, 4 + bonus * 3, name);
                    }
                }
            }
            _ => unreachable!(),
        }
        self.discard.push(card);
        self.clean_up();
    }

    fn lane_targets(&self, lane: u8) -> Vec<u8> {
        (0..ROWS)
            .rev()
            .filter_map(|row| self.occupant(row * LANES + lane))
            .collect()
    }

    fn stagger(&mut self, id: u8) {
        if let Some(enemy) = self.find_mut(id) {
            if enemy.kind == 5 {
                enemy.power = enemy.power.saturating_sub(4);
                self.note("督工的意图强度 −4");
            } else {
                enemy.staggered = true;
                self.note("打断 · 敌人本轮无法行动");
            }
        }
    }

    fn clean_up(&mut self) {
        self.view.enemies.retain(|enemy| enemy.hp > 0);
        if self.view.echo_enemy != NEVER && self.find(self.view.echo_enemy).is_none() {
            self.view.echo_enemy = NEVER;
            self.view.echo_cell = NEVER;
            self.view.echo_spent = true;
        }
        if self.view.hp == 0 {
            self.view.phase = DescentPhase::Lost;
        } else if self.view.enemies.is_empty() {
            self.view.wins = self.view.wins.saturating_add(1);
            if self.view.sector == 0 && self.current_node() == DescentNode::Warden {
                self.view.phase = DescentPhase::Won;
            } else {
                if self.has(2) {
                    self.view.hp = (self.view.hp + 3).min(self.view.max_hp);
                }
                let mut choices: Vec<u8> = (2..18).collect();
                self.shuffle(&mut choices);
                choices.truncate(3);
                if self.view.sector != 0 && self.current_node() == DescentNode::Warden {
                    for card in &mut choices {
                        *card |= 128;
                    }
                }
                self.view.draft = choices;
                self.view.phase = DescentPhase::Draft;
            }
        }
    }

    fn start_round(&mut self) {
        self.view.round += 1;
        self.view.guard = if self.has(0) { 2 } else { 0 };
        self.view.energy = if self.has(3) && self.view.round == 1 {
            4
        } else {
            3
        };
        self.view.refund = false;
        self.view.echo_enemy = NEVER;
        self.view.echo_cell = NEVER;
        self.view.echo_spent = false;
        self.draw(MAX_HAND.saturating_sub(self.view.hand.len()));
        let round = self.view.round;
        let depth = self.view.row;
        self.view.vents.clear();
        if self.view.sector != 0 {
            self.mark_terrain();
        } else if depth == 3 {
            let lane = self.view.path.last().copied().unwrap_or(0);
            self.view
                .vents
                .extend([3 + (round + lane) % 3, 6 + (round + lane + 1) % 3]);
        }
        for enemy in &mut self.view.enemies {
            let rank = enemy.cell / LANES;
            let (intent, power, reach) = if self.view.sector != 0 && enemy.kind == 5 {
                endless::warden_intent(self.view.terrain, rank, round, enemy.hp)
            } else {
                catalog::intent(enemy.kind, rank, round, enemy.hp)
            };
            enemy.intent = intent;
            enemy.power = power
                + if matches!(intent, DescentIntent::Attack | DescentIntent::Sweep) {
                    if self.view.sector == 0 {
                        depth / 3
                    } else {
                        (self.view.sector / 3).min(3) as u8
                    }
                } else {
                    0
                };
            enemy.reach = reach;
            enemy.staggered = false;
        }
    }

    fn enemy_turn(&mut self) {
        let saved = self.view.hand.get(usize::from(self.view.hold)).copied();
        if saved.is_some() {
            self.view.hand.remove(usize::from(self.view.hold));
        }
        self.discard.append(&mut self.view.hand);
        self.view.hand.extend(saved);
        self.view.hold = NEVER;
        for enemy in &mut self.view.enemies {
            enemy.exposed = false;
        }
        let mut order: Vec<_> = self.view.enemies.iter().map(|e| (e.cell, e.id)).collect();
        order.sort_unstable();
        for (_, id) in order {
            if self.view.hp == 0 {
                break;
            }
            let Some(e) = self.find(id).cloned() else {
                continue;
            };
            if e.staggered {
                continue;
            }
            match e.intent {
                DescentIntent::Attack => {
                    if e.cell / LANES <= e.reach {
                        self.lose(e.power, &e.name);
                    } else {
                        self.note(format!("{}超出射程 · 攻击落空", e.name));
                    }
                }
                DescentIntent::Sweep => {
                    let other = self
                        .view
                        .enemies
                        .iter()
                        .filter(|other| other.hp > 0 && other.id != id)
                        .count() as u8;
                    self.lose(e.power + other * 2, &e.name);
                }
                DescentIntent::March => self.slide(id, -1, e.power, false),
                DescentIntent::Fortify => {
                    if let Some(current) = self.find_mut(id) {
                        current.guard = current.guard.saturating_add(e.power).min(12);
                    }
                    self.slide(id, -1, 1, false);
                }
                DescentIntent::Summon => {
                    if let Some(cell) = [9, 10, 11]
                        .into_iter()
                        .find(|&cell| self.occupant(cell).is_none())
                    {
                        self.spawn(0, cell, 0);
                        self.note(format!("{}召来一只猎犬", e.name));
                    }
                }
            }
        }
        if self.view.hp > 0 {
            if self.view.sector != 0 {
                self.trigger_terrain();
            } else {
                for index in 0..self.view.vents.len() {
                    let cell = self.view.vents[index];
                    if let Some(id) = self.occupant(cell) {
                        self.deal(id, 4, "炉口喷发");
                    }
                }
            }
        }
        // Rising pressure prevents indefinite blocking and makes routing kills valuable.
        if self.view.round >= 7 && self.view.enemies.iter().any(|e| e.hp > 0) {
            self.lose(self.view.round - 5, "矿压上升");
        }
        self.clean_up();
        if self.view.phase == DescentPhase::Fight {
            self.start_round();
        }
    }

    fn lose(&mut self, amount: u8, source: &str) {
        let blocked = amount.min(self.view.guard);
        self.view.guard -= blocked;
        let loss = (amount - blocked).min(self.view.hp);
        self.view.hp -= loss;
        if loss != 0 {
            self.note(format!("{source} · 生命 −{loss}"));
        } else if blocked != 0 {
            self.note(format!("{source} · 护甲挡住 {blocked}"));
        }
    }
}

#[cfg(test)]
mod tests;
