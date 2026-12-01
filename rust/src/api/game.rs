use crate::geometry::{self, Grid, SIDE};
use flutter_rust_bridge::frb;

const LIMIT: u8 = 24;

#[derive(Clone, Copy, Debug)]
pub struct Stroke {
    pub x: i8,
    pub y: i8,
    pub u: i8,
    pub v: i8,
}
pub struct Template {
    pub strokes: Vec<Stroke>,
}
#[frb(sync)]
pub fn templates() -> Vec<Template> {
    geometry::catalog()
        .into_iter()
        .map(|strokes| Template { strokes })
        .collect()
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Piece {
    pub id: u8,
    pub shape: u8,
    pub x: i8,
    pub y: i8,
    pub rotation: u8,
    pub fixed: bool,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Verb {
    Place,
    Shift,
    Gather,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Move {
    pub turn: u8,
    pub verb: Verb,
    pub card: u8,
    pub x: i8,
    pub y: i8,
    pub rotation: u8,
}
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Rule {
    Legal,
    Finished,
    Stale,
    UnknownCard,
    Fixed,
    Outside,
    Crossing,
    Overlap,
    Detached,
    Unchanged,
    Angle,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Life {
    pub id: u16,
    pub owner: u8,
    pub born: u8,
    pub points: u8,
    pub shell: bool,
    pub cells: Vec<u8>,
}
#[derive(Clone)]
struct Region {
    boundary: Vec<(u8, u8)>,
    life: Life,
}

pub struct Forecast {
    pub rule: Rule,
    pub births: Vec<Life>,
    pub losses: Vec<Life>,
    pub harvest: Vec<Life>,
}
impl Forecast {
    fn new(rule: Rule) -> Self {
        Self {
            rule,
            births: vec![],
            losses: vec![],
            harvest: vec![],
        }
    }
}
pub struct Table {
    pub turn: u8,
    pub limit: u8,
    pub side: u8,
    pub pieces: Vec<Piece>,
    pub hand: Vec<u8>,
    pub regions: Vec<Life>,
    pub gallery: Vec<Life>,
    pub scores: Vec<u16>,
}

#[frb(opaque)]
pub struct Match {
    board: Vec<Piece>,
    turn: u8,
    hands: [[u8; 3]; 2],
    deck: Vec<u8>,
    regions: Vec<Region>,
    gallery: Vec<Life>,
    next_life: u16,
}

fn piece(id: u8, shape: u8, x: i8, y: i8, rotation: u8) -> Piece {
    Piece {
        id,
        shape,
        x,
        y,
        rotation,
        fixed: false,
    }
}

#[frb(sync)]
pub fn start_match(seed: u32) -> Match {
    let mut state = if seed == 0 { 0x93f18b21 } else { seed };
    let mut deck = Vec::with_capacity(36);
    for _ in 0..3 {
        let mut bag: Vec<u8> = (0..12).collect();
        for i in (1..bag.len()).rev() {
            state ^= state << 13;
            state ^= state >> 17;
            state ^= state << 5;
            bag.swap(i, state as usize % (i + 1));
        }
        deck.extend(bag);
    }
    let last = deck.len() - 1;
    let elbow = deck.iter().rposition(|&s| s == 1).unwrap();
    deck.swap(last, elbow);
    let hands = std::array::from_fn(|_| std::array::from_fn(|_| deck.pop().unwrap()));
    Match {
        board: vec![
            piece(1, 0, 3, 3, 0),
            piece(2, 0, 5, 3, 1),
            piece(40, 5, 3, 3, 2),
            piece(41, 2, 5, 5, 0),
        ],
        turn: 0,
        hands,
        deck,
        regions: vec![],
        gallery: vec![],
        next_life: 1,
    }
}

struct Outcome {
    forecast: Forecast,
    piece: Option<Piece>,
    regions: Vec<Region>,
}

impl Match {
    #[frb(sync)]
    pub fn table(&self) -> Table {
        let mut scores = vec![0; 2];
        for l in &self.gallery {
            scores[l.owner as usize] += u16::from(l.points);
        }
        Table {
            turn: self.turn,
            limit: LIMIT,
            side: SIDE as u8,
            pieces: self.board.clone(),
            hand: self.hands[self.turn as usize % 2].to_vec(),
            regions: self.regions.iter().map(|r| r.life.clone()).collect(),
            gallery: self.gallery.clone(),
            scores,
        }
    }

    #[frb(sync)]
    pub fn preview(&self, action: Move) -> Forecast {
        match self.evaluate(action) {
            Ok(out) => out.forecast,
            Err(rule) => Forecast::new(rule),
        }
    }

    #[frb(sync)]
    pub fn commit(&mut self, action: Move) -> Forecast {
        let out = match self.evaluate(action) {
            Ok(out) => out,
            Err(rule) => return Forecast::new(rule),
        };
        if let Some(p) = out.piece {
            match action.verb {
                Verb::Place => {
                    self.board.push(p);
                    self.hands[self.turn as usize % 2][action.card as usize] =
                        self.deck.pop().expect("three bags cover the turn limit");
                }
                Verb::Shift => {
                    self.board
                        .iter_mut()
                        .find(|old| old.id == p.id)
                        .unwrap()
                        .clone_from(&p);
                }
                Verb::Gather => unreachable!(),
            }
        }
        self.gallery.extend(out.forecast.harvest.iter().cloned());
        self.next_life += out.forecast.births.len() as u16;
        self.regions = out.regions;
        self.turn += 1;
        out.forecast
    }

    #[frb(sync)]
    pub fn suggest(&self, slot: u8) -> Option<Move> {
        let shape = *self.hands[self.turn as usize % 2].get(slot as usize)?;
        if self.turn >= LIMIT {
            return None;
        }
        let base = Grid::from_board(&self.board, None);
        let mut best = None;
        let mut rank = None;
        for rotation in 0..4 {
            for y in 0..=SIDE as i8 {
                for x in 0..=SIDE as i8 {
                    let p = piece(self.turn + 3, shape, x, y, rotation);
                    if let Ok(joins) = base.clone().insert(p, true) {
                        let score = (joins, -(i16::from(x) - 4).abs() - (i16::from(y) - 4).abs());
                        if rank.is_none_or(|r| score > r) {
                            rank = Some(score);
                            best = Some(Move {
                                turn: self.turn,
                                verb: Verb::Place,
                                card: slot,
                                x,
                                y,
                                rotation,
                            });
                        }
                    }
                }
            }
        }
        best
    }

    fn evaluate(&self, a: Move) -> Result<Outcome, Rule> {
        if self.turn >= LIMIT {
            return Err(Rule::Finished);
        }
        if a.turn != self.turn {
            return Err(Rule::Stale);
        }
        let owner = self.turn % 2;
        let mut forecast = Forecast::new(Rule::Legal);
        if a.verb == Verb::Gather {
            let mut regions = self.regions.clone();
            for region in &mut regions {
                let l = &mut region.life;
                if !l.shell && l.owner == owner && self.turn >= l.born + 2 {
                    forecast.harvest.push(l.clone());
                    l.shell = true;
                }
            }
            return Ok(Outcome {
                forecast,
                piece: None,
                regions,
            });
        }
        let (p, skip) = match a.verb {
            Verb::Place => {
                let shape = *self.hands[owner as usize]
                    .get(a.card as usize)
                    .ok_or(Rule::UnknownCard)?;
                (piece(self.turn + 3, shape, a.x, a.y, a.rotation), None)
            }
            Verb::Shift => {
                let old = self
                    .board
                    .iter()
                    .find(|p| p.id == a.card)
                    .ok_or(Rule::UnknownCard)?;
                if old.fixed {
                    return Err(Rule::Fixed);
                }
                if (a.x, a.y, a.rotation) == (old.x, old.y, old.rotation) {
                    return Err(Rule::Unchanged);
                }
                (
                    Piece {
                        x: a.x,
                        y: a.y,
                        rotation: a.rotation,
                        fixed: true,
                        ..*old
                    },
                    Some(old.id),
                )
            }
            Verb::Gather => unreachable!(),
        };
        let mut grid = Grid::from_board(&self.board, skip);
        grid.insert(p, true)?;
        if skip.is_some() && grid == Grid::from_board(&self.board, None) {
            return Err(Rule::Unchanged);
        }
        let mut regions = Vec::new();
        for face in grid.faces() {
            if let Some(old) = self.regions.iter().find(|r| r.boundary == face.boundary) {
                regions.push(old.clone());
            } else {
                let life = Life {
                    id: self.next_life + forecast.births.len() as u16,
                    owner,
                    born: self.turn,
                    points: match face.cells.len() {
                        2..=3 => 1,
                        4..=7 => 2,
                        _ => 3,
                    },
                    shell: false,
                    cells: face.cells,
                };
                forecast.births.push(life.clone());
                regions.push(Region {
                    boundary: face.boundary,
                    life,
                });
            }
        }
        forecast.losses.extend(
            self.regions
                .iter()
                .filter(|r| !r.life.shell && !regions.iter().any(|n| n.life.id == r.life.id))
                .map(|r| r.life.clone()),
        );
        Ok(Outcome {
            forecast,
            piece: Some(p),
            regions,
        })
    }
}
