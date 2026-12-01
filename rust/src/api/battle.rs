mod ai;
mod catalog;
#[cfg(test)]
mod tests;

use catalog::{CardEffect as Effect, DECKS, PRINTS, RIVALS};
use flutter_rust_bridge::frb;

const EDGE: i16 = 12;
const NONE: i8 = 127;
const FOLD_POSITIONS: [i8; 7] = [-9, -6, -3, 0, 3, 6, 9];
const EXPEDITION_HEALTH: i16 = 48;
const MAX_ROUND: u8 = 20;
const TURN_ENERGY: u8 = 3;
const PLAY: u8 = 0;
const FOLD: u8 = 1;
const PASS: u8 = 2;
const SWAP: u8 = 3;
const REST: u8 = 4;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum BattlePhase {
    Fighting,
    Reward,
    Ended,
}

pub struct BattleCard {
    pub name: String,
    pub cost: u8,
    pub text: String,
}

#[frb(sync)]
pub fn battle_catalog() -> Vec<BattleCard> {
    PRINTS
        .iter()
        .map(|p| BattleCard {
            name: p.name.into(),
            cost: p.cost,
            text: p.text.into(),
        })
        .collect()
}

#[frb(sync)]
pub fn battle_fold_positions() -> Vec<i8> {
    FOLD_POSITIONS.to_vec()
}

pub struct BattleView {
    pub phase: BattlePhase,
    pub revision: u32,
    pub stage: u8,
    pub round: u8,
    pub turn: u8,
    pub pressure: i16,
    pub hp: Vec<i16>,
    pub max_hp: Vec<i16>,
    pub shield: Vec<i16>,
    pub anchor: Vec<i16>,
    pub energy: u8,
    pub hand: Vec<u8>,
    pub deck: Vec<u8>,
    pub rewards: Vec<u8>,
    pub rival: String,
    pub winner: i8,
    /// Signed position of the shared fold point, or 127 when absent.
    pub fold: i8,
    /// The last used socket, which stays closed until a different one is hit.
    pub scar: i8,
    pub echo: bool,
    pub echo_refund_used: bool,
    /// Destination of the stroke before any rebound, or 127 when absent.
    pub tip: i8,
    /// Damage at the fold or wall before shields, excluding echo damage.
    pub strike: i16,
    pub echo_tip: i8,
    pub echo_strike: i16,
    pub fracture: i8,
}

#[frb(ignore)]
#[derive(Clone)]
struct Seat {
    hp: i16,
    max_hp: i16,
    shield: i16,
    anchor: i16,
    deck: Vec<u8>,
    draw: Vec<u8>,
    discard: Vec<u8>,
    hand: Vec<u8>,
}

impl Seat {
    fn new(deck: &[u8], hp: i16, max_hp: i16, rng: &mut u32) -> Self {
        let mut seat = Self {
            hp,
            max_hp,
            deck: deck.to_vec(),
            draw: deck.to_vec(),
            shield: 0,
            anchor: 0,
            discard: Vec::new(),
            hand: Vec::new(),
        };
        shuffle(&mut seat.draw, rng);
        seat
    }

    fn draw(&mut self, rng: &mut u32) {
        if self.draw.is_empty() {
            std::mem::swap(&mut self.draw, &mut self.discard);
            shuffle(&mut self.draw, rng);
        }
        if let Some(id) = self.draw.pop() {
            self.hand.push(id);
        }
    }
}

fn shuffle(values: &mut [u8], rng: &mut u32) {
    for high in (1..values.len()).rev() {
        *rng ^= *rng << 13;
        *rng ^= *rng >> 17;
        *rng ^= *rng << 5;
        values.swap(high, *rng as usize % (high + 1));
    }
}

#[frb(opaque)]
#[derive(Clone)]
pub struct RiftBattle {
    solo: bool,
    phase: BattlePhase,
    stage: u8,
    round: u8,
    first: usize,
    turn: usize,
    pressure: i16,
    seats: [Seat; 2],
    energy: u8,
    rng: u32,
    revision: u32,
    winner: i8,
    rewards: [u8; 3],
    fold: Option<i8>,
    scar: Option<i8>,
    echo: bool,
    echo_refund_used: bool,
    stroke: Option<FractureStroke>,
}

#[frb(ignore)]
#[derive(Clone, Copy)]
struct FractureStroke {
    tip: i8,
    strike: i16,
    echo_tip: i8,
    echo_strike: i16,
    target: i8,
}

impl FractureStroke {
    fn new(tip: i8) -> Self {
        Self {
            tip,
            strike: 0,
            echo_tip: NONE,
            echo_strike: 0,
            target: -1,
        }
    }
}

#[frb(sync)]
pub fn new_rift_battle(solo: bool, deck_a: u8, deck_b: u8, seed: u32) -> RiftBattle {
    let mut rng = if seed == 0 { 0x79afe29d } else { seed };
    let deck = |index: u8| &DECKS[usize::from(index).min(DECKS.len() - 1)];
    let (opponent, hp) = if solo {
        (&RIVALS[0].2, RIVALS[0].1)
    } else {
        (deck(deck_b), 40)
    };
    let health = if solo { EXPEDITION_HEALTH } else { 40 };
    let mut battle = RiftBattle {
        solo,
        phase: BattlePhase::Fighting,
        stage: 0,
        round: 1,
        first: usize::from(!solo && seed & 1 == 1),
        turn: 0,
        pressure: 0,
        seats: [
            Seat::new(deck(deck_a), health, health, &mut rng),
            Seat::new(opponent, hp, hp, &mut rng),
        ],
        energy: 0,
        rng,
        revision: 0,
        winner: -1,
        rewards: [9, 14, 17],
        fold: solo.then_some(3),
        scar: None,
        echo: false,
        echo_refund_used: false,
        stroke: None,
    };
    if solo {
        // Teach fold → echo using the same two cards in every starter deck.
        for id in [0, 1, 3] {
            let pile = &mut battle.seats[0].draw;
            let position = pile
                .iter()
                .position(|&card| card == id)
                .expect("starter card");
            let card = pile.remove(position);
            battle.seats[0].hand.push(card);
        }
    }
    battle.start_turn(battle.first);
    battle
}

impl RiftBattle {
    #[frb(sync)]
    pub fn view(&self, viewer: u8) -> BattleView {
        let player = self.seats.get(usize::from(viewer));
        BattleView {
            phase: self.phase,
            revision: self.revision,
            stage: self.stage,
            round: self.round,
            turn: self.turn as u8,
            pressure: self.pressure,
            hp: self.seats.iter().map(|s| s.hp).collect(),
            max_hp: self.seats.iter().map(|s| s.max_hp).collect(),
            shield: self.seats.iter().map(|s| s.shield).collect(),
            anchor: self.seats.iter().map(|s| s.anchor).collect(),
            energy: self.energy,
            hand: player
                .filter(|_| self.turn == usize::from(viewer))
                .map_or_else(Vec::new, |s| s.hand.clone()),
            deck: player.map_or_else(Vec::new, |s| s.deck.clone()),
            rewards: if self.phase == BattlePhase::Reward && viewer == 0 {
                self.rewards.to_vec()
            } else {
                vec![]
            },
            rival: if self.solo {
                RIVALS[usize::from(self.stage)].0
            } else {
                "赤弦"
            }
            .into(),
            winner: self.winner,
            fold: self.fold.unwrap_or(NONE),
            scar: self.scar.unwrap_or(NONE),
            echo: self.echo,
            echo_refund_used: self.echo_refund_used,
            tip: self.stroke.map_or(NONE, |stroke| stroke.tip),
            strike: self.stroke.map_or(0, |stroke| stroke.strike),
            echo_tip: self.stroke.map_or(NONE, |stroke| stroke.echo_tip),
            echo_strike: self.stroke.map_or(0, |stroke| stroke.echo_strike),
            fracture: self.stroke.map_or(-1, |stroke| stroke.target),
        }
    }

    #[frb(sync)]
    pub fn apply(&mut self, seat: u8, command: u8, slot: u8, revision: u32) -> bool {
        if revision != self.revision {
            return false;
        }
        let previous = self.stroke.take();
        if !self.act(usize::from(seat), command, slot) {
            self.stroke = previous;
            return false;
        }
        self.revision += 1;
        true
    }

    #[frb(sync)]
    pub fn preview(&self, seat: u8, command: u8, slot: u8) -> Option<BattleView> {
        let mut copy = self.clone();
        copy.apply(seat, command, slot, self.revision)
            .then(|| copy.view(seat))
    }

    #[frb(sync)]
    pub fn ai_move(&self, forecast: bool) -> Vec<u8> {
        if !self.solo
            || self.phase != BattlePhase::Fighting
            || (forecast && self.turn != 0)
            || (!forecast && self.turn != 1)
        {
            return vec![];
        }
        let mut copy = self.clone();
        if forecast {
            copy.act(0, PASS, 0);
        }
        if copy.phase != BattlePhase::Fighting {
            return vec![];
        }
        let (command, slot) = ai::choose(&copy, 1);
        let id = if command == PLAY {
            copy.seats[1].hand[usize::from(slot)]
        } else {
            u8::MAX
        };
        let mut intent = vec![command, slot, id];
        if forecast {
            let initial_hp = copy.seats[0].hp;
            let mut action = (command, slot);
            while action.0 != PASS && copy.act(1, action.0, action.1) {
                if copy.phase != BattlePhase::Fighting {
                    break;
                }
                action = ai::choose(&copy, 1);
            }
            intent.push((initial_hp - copy.seats[0].hp) as u8);
        }
        intent
    }

    fn act(&mut self, seat: usize, command: u8, slot: u8) -> bool {
        if self.phase == BattlePhase::Reward {
            if seat != 0 {
                return false;
            }
            return match command {
                REST if slot == 0 => {
                    self.advance(None);
                    true
                }
                SWAP => {
                    let (reward, position) = (usize::from(slot / 10), usize::from(slot % 10));
                    let Some(&id) = self.rewards.get(reward) else {
                        return false;
                    };
                    self.advance(Some((position, id)));
                    true
                }
                _ => false,
            };
        }
        if self.phase != BattlePhase::Fighting || self.turn != seat {
            return false;
        }
        match command {
            PLAY => {
                let slot = usize::from(slot);
                let Some(&id) = self.seats[seat].hand.get(slot) else {
                    return false;
                };
                let card = &PRINTS[usize::from(id)];
                if card.cost > self.energy {
                    return false;
                }
                self.energy -= card.cost;
                self.seats[seat].hand.remove(slot);
                for &effect in card.effects {
                    self.effect(seat, effect);
                }
                self.seats[seat].discard.push(id);
            }
            FOLD => {
                let Some(&position) = FOLD_POSITIONS.get(usize::from(slot)) else {
                    return false;
                };
                if self.energy == 0 || !self.can_fold(position) {
                    return false;
                }
                self.energy -= 1;
                self.fold = Some(position);
            }
            PASS if slot == 0 => {
                self.seats[seat].discard.append(&mut self.seats[seat].hand);
                if seat != self.first {
                    if self.round == MAX_ROUND {
                        self.winner = if self.solo {
                            1
                        } else {
                            match self.seats[0].hp.cmp(&self.seats[1].hp) {
                                std::cmp::Ordering::Greater => 0,
                                std::cmp::Ordering::Less => 1,
                                std::cmp::Ordering::Equal => 2,
                            }
                        };
                        self.phase = BattlePhase::Ended;
                        return true;
                    }
                    self.round += 1;
                }
                self.start_turn(1 - seat);
            }
            _ => return false,
        }
        let target = 1 - seat;
        if self.seats[target].hp == 0 {
            self.winner = seat as i8;
            self.phase = if self.solo && seat == 0 && usize::from(self.stage) + 1 < RIVALS.len() {
                BattlePhase::Reward
            } else {
                BattlePhase::Ended
            };
        }
        true
    }

    fn lead(&self, seat: usize) -> i16 {
        if seat == 0 {
            self.pressure
        } else {
            -self.pressure
        }
    }

    fn write_lead(&mut self, seat: usize, value: i16) {
        self.pressure = if seat == 0 { value } else { -value };
    }

    fn can_fold(&self, position: i8) -> bool {
        self.pressure != i16::from(position)
            && self.fold != Some(position)
            && self.scar != Some(position)
    }

    fn fold_lead(&self, seat: usize) -> Option<i16> {
        self.fold.map(|point| relative(seat, i16::from(point)))
    }

    fn echo_lead(&self, seat: usize) -> Option<i16> {
        self.scar
            .filter(|_| self.echo)
            .map(|point| relative(seat, i16::from(point)))
    }

    fn damage(&mut self, target: usize, amount: i16) {
        let seat = &mut self.seats[target];
        let blocked = amount.min(seat.shield);
        seat.shield -= blocked;
        seat.hp = (seat.hp - (amount - blocked)).max(0);
    }

    fn push(&mut self, seat: usize, amount: i16, hold: bool) {
        let target = 1 - seat;
        let blocked = amount.abs().min(self.seats[target].anchor);
        self.seats[target].anchor -= blocked;
        let start = self.lead(seat);
        let force = amount.abs() - blocked;
        if force == 0 {
            return;
        }
        let direction = amount.signum();
        let next = start + direction * force;
        let reaches = |position: i16, end: i16| {
            (position - start) * direction > 0 && (end - position) * direction >= 0
        };
        let fold = self.fold_lead(seat).filter(|&point| reaches(point, next));
        let tip = fold.unwrap_or(next.clamp(-EDGE, EDGE));
        let mut stroke = FractureStroke::new(relative(seat, tip) as i8);
        if let Some(echo) = self.echo_lead(seat).filter(|&point| reaches(point, tip)) {
            self.echo = false;
            stroke.echo_tip = relative(seat, echo) as i8;
            stroke.echo_strike = if self.stage == 3 { 5 } else { 3 };
            self.damage(target, stroke.echo_strike);
            if !self.echo_refund_used && self.energy < TURN_ENERGY {
                self.energy += 1;
                self.echo_refund_used = true;
            }
        }
        if fold.is_some() {
            self.scar = self.fold.take();
            self.echo = true;
            stroke.strike = 3 + force - (tip - start).abs();
            if hold {
                self.write_lead(seat, tip);
            }
        } else if tip.abs() == EDGE {
            stroke.strike = 2 + (next.abs() - EDGE).min(3);
            if self.stage == 2 {
                stroke.strike += 2;
            }
            // The rebound must leave a fold at the center available to hit.
            self.write_lead(seat, if self.fold == Some(0) { direction } else { 0 });
        } else {
            self.write_lead(seat, tip);
        }
        if stroke.strike > 0 {
            self.damage(target, stroke.strike);
        }
        if stroke.strike > 0 || stroke.echo_strike > 0 {
            stroke.target = target as i8;
        }
        self.stroke = Some(stroke);
    }

    fn effect(&mut self, seat: usize, effect: Effect) {
        let lead = self.lead(seat);
        let player = &mut self.seats[seat];
        match effect {
            Effect::Push(n) => self.push(seat, n, false),
            Effect::Hold(n) => self.push(seat, n, true),
            Effect::Ward(n) => player.shield += n,
            Effect::Anchor(n) => player.anchor += n,
            Effect::Repair(n) => player.hp = (player.hp + n).min(player.max_hp),
            Effect::Cut(n) => {
                self.seats[1 - seat].shield = (self.seats[1 - seat].shield - n).max(0)
            }
            Effect::Amplify(a, b) => self.push(
                seat,
                if self.fold.is_some() || self.echo {
                    b
                } else {
                    a
                },
                false,
            ),
            Effect::Backstroke => {
                let amount = if [self.fold_lead(seat), self.echo_lead(seat)]
                    .into_iter()
                    .flatten()
                    .any(|point| point < lead)
                {
                    -8
                } else {
                    4
                };
                self.push(seat, amount, false);
            }
            Effect::Center => self.push(
                seat,
                if lead == 0 {
                    2
                } else {
                    -lead.signum() * lead.abs().min(4)
                },
                false,
            ),
            Effect::Seek(amount, fallback) => {
                let direction = self
                    .fold_lead(seat)
                    .or_else(|| self.echo_lead(seat).filter(|&echo| echo != lead))
                    .map(|point| (point - lead).signum());
                self.push(
                    seat,
                    direction.map_or(fallback, |direction| direction * amount),
                    false,
                );
            }
            Effect::SetFold if self.fold.is_none() => {
                let direction = if seat == 0 { 1 } else { -1 };
                self.fold = FOLD_POSITIONS
                    .into_iter()
                    .filter(|&point| i16::from(point) * direction > lead && self.can_fold(point))
                    .min_by_key(|&point| i16::from(point) * direction);
            }
            Effect::BesideFold => {
                if let Some(point) = self.fold_lead(seat) {
                    let position = point + (lead - point).signum();
                    self.write_lead(seat, position);
                    if lead != position {
                        self.stroke = Some(FractureStroke::new(self.pressure as i8));
                    }
                }
            }
            Effect::Draw => player.draw(&mut self.rng),
            _ => (),
        }
    }

    fn start_turn(&mut self, seat: usize) {
        self.turn = seat;
        self.energy = TURN_ENERGY;
        self.echo_refund_used = false;
        if self.stage == 1 && seat == self.first {
            self.echo = self.scar.is_some();
        }
        let player = &mut self.seats[seat];
        player.shield = 0;
        player.anchor = 0;
        let hand_size = if self.solo && seat == 1 && self.stage < 3 {
            4
        } else {
            5
        };
        for _ in player.hand.len()..hand_size {
            player.draw(&mut self.rng);
        }
    }

    fn advance(&mut self, swap: Option<(usize, u8)>) {
        self.stage += 1;
        let mut deck = self.seats[0].deck.clone();
        let recovered = if let Some((position, id)) = swap {
            deck[position] = id;
            12
        } else {
            24
        };
        let health = (self.seats[0].hp + recovered).min(EXPEDITION_HEALTH);
        let (_, enemy_health, enemy_deck) = RIVALS[usize::from(self.stage)];
        self.seats = [
            Seat::new(&deck, health, EXPEDITION_HEALTH, &mut self.rng),
            Seat::new(&enemy_deck, enemy_health, enemy_health, &mut self.rng),
        ];
        self.rewards = match self.stage {
            1 => [5, 11, 15],
            _ => [2, 12, 16],
        };
        (self.pressure, self.fold) = match self.stage {
            1 => (2, Some(-3)),
            2 => (-3, Some(3)),
            _ => (0, None),
        };
        self.scar = None;
        self.echo = false;
        self.round = 1;
        self.winner = -1;
        self.phase = BattlePhase::Fighting;
        self.start_turn(0);
    }
}

fn relative(seat: usize, position: i16) -> i16 {
    if seat == 0 {
        position
    } else {
        -position
    }
}
