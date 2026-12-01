use crate::api::game::{Piece, Rule, Stroke};

pub(crate) const SIDE: usize = 8;
const NODES: usize = (SIDE + 1) * (SIDE + 1);
type Line = (i8, i8, i8, i8);

// Segment ends are ports. The interior of a long segment is solid.
const SHAPES: [&[Line]; 12] = [
    &[(0, 0, 1, 0), (1, 0, 2, 0)],
    &[(0, 0, 0, 2), (0, 2, 2, 2)],
    &[(0, 0, 1, 0), (1, 0, 1, -1), (1, -1, 2, -1)],
    &[(0, 0, 0, -1), (0, -1, 1, -1), (1, -1, 1, 0)],
    &[(0, 0, 1, 0), (1, 0, 2, 0), (1, 0, 1, -1)],
    &[(0, 0, 0, 1), (0, 1, 2, 1)],
    &[(0, 0, 1, 0), (1, 0, 1, 2), (1, 2, 2, 2)],
    &[(0, 0, 0, -1), (0, -1, 2, -1), (2, -1, 2, 0)],
    &[(0, 0, 1, 0), (1, 0, 3, 0)],
    &[(0, 0, 1, 0), (1, 0, 1, 1), (1, 1, 2, 1), (2, 1, 2, 2)],
    &[(0, 0, 0, 1), (0, 1, 0, 2), (0, 1, 1, 1), (1, 1, 1, 0)],
    &[(0, 0, 1, 0)],
];

pub(crate) fn catalog() -> Vec<Vec<Stroke>> {
    SHAPES
        .iter()
        .map(|shape| {
            shape
                .iter()
                .map(|&(x, y, u, v)| Stroke { x, y, u, v })
                .collect()
        })
        .collect()
}

fn transform(p: Piece, x: i8, y: i8) -> (i16, i16) {
    let (x, y) = match p.rotation {
        0 => (x, y),
        1 => (-y, x),
        2 => (-x, -y),
        _ => (y, -x),
    };
    (i16::from(p.x) + i16::from(x), i16::from(p.y) + i16::from(y))
}

fn node(x: i16, y: i16) -> usize {
    y as usize * (SIDE + 1) + x as usize
}
fn edge(a: usize, b: usize) -> usize {
    a.min(b) * 2 + usize::from(a.abs_diff(b) > 1)
}

#[derive(Clone, PartialEq, Eq)]
pub(crate) struct Grid {
    walls: [u8; NODES * 2],
    // 0 free, 1 port, 2 segment interior
    nodes: [u8; NODES],
}

impl Default for Grid {
    fn default() -> Self {
        Self {
            walls: [0; NODES * 2],
            nodes: [0; NODES],
        }
    }
}

impl Grid {
    // The caller discards this scratch grid on error. Existing occupancy is
    // inspected before insertion so a card's own bends cannot count as joins.
    pub(crate) fn insert(&mut self, p: Piece, require_join: bool) -> Result<u8, Rule> {
        let shape = SHAPES.get(usize::from(p.shape)).ok_or(Rule::UnknownCard)?;
        if p.rotation > 3 {
            return Err(Rule::Angle);
        }
        let mut joins = [false; NODES];
        for &(x, y, u, v) in *shape {
            let (mut x, mut y) = transform(p, x, y);
            let (u, v) = transform(p, u, v);
            if [x, y, u, v].iter().any(|n| !(0..=SIDE as i16).contains(n)) {
                return Err(Rule::Outside);
            }
            let (dx, dy) = ((u - x).signum(), (v - y).signum());
            let start = node(x, y);
            loop {
                let i = node(x, y);
                let end = (x, y) == (u, v);
                if self.nodes[i] != 0 {
                    if self.nodes[i] != 1 || (i != start && !end) {
                        return Err(Rule::Crossing);
                    }
                    joins[i] = true;
                }
                if end {
                    break;
                }
                x += dx;
                y += dy;
                if self.walls[edge(i, node(x, y))] != 0 {
                    return Err(Rule::Overlap);
                }
            }
        }
        let count = joins.iter().filter(|p| **p).count() as u8;
        if require_join && count == 0 {
            return Err(Rule::Detached);
        }
        for &(x, y, u, v) in *shape {
            let (mut x, mut y) = transform(p, x, y);
            let (u, v) = transform(p, u, v);
            let (dx, dy) = ((u - x).signum(), (v - y).signum());
            self.nodes[node(x, y)] = 1;
            while (x, y) != (u, v) {
                let i = node(x, y);
                x += dx;
                y += dy;
                let j = node(x, y);
                self.walls[edge(i, j)] = p.id;
                self.nodes[j] = if (x, y) == (u, v) { 1 } else { 2 };
            }
        }
        Ok(count)
    }

    pub(crate) fn from_board(board: &[Piece], skip: Option<u8>) -> Self {
        let mut grid = Self::default();
        for p in board.iter().filter(|p| Some(p.id) != skip) {
            grid.insert(*p, false)
                .expect("committed board must embed without crossings");
        }
        grid
    }

    pub(crate) fn faces(&self) -> Vec<Face> {
        let mut labels = [0u8; SIDE * SIDE];
        let mut queue = [0usize; SIDE * SIDE];
        let mut faces = Vec::new();
        for start in 0..labels.len() {
            if labels[start] != 0 {
                continue;
            }
            let label = (start + 1) as u8;
            labels[start] = label;
            queue[0] = start;
            let (mut head, mut tail, mut open) = (0, 1, false);
            while head < tail {
                let cell = queue[head];
                head += 1;
                for (wall, next) in neighbors(cell) {
                    if self.walls[wall] != 0 {
                        continue;
                    }
                    match next {
                        None => open = true,
                        Some(i) if labels[i] == 0 => {
                            labels[i] = label;
                            queue[tail] = i;
                            tail += 1;
                        }
                        _ => (),
                    }
                }
            }
            if open || tail < 2 {
                continue;
            }
            let mut boundary = Vec::new();
            for &cell in &queue[..tail] {
                for (wall, next) in neighbors(cell) {
                    // A dangling branch has the same face on both sides.
                    if next.is_none_or(|i| labels[i] != label) {
                        boundary.push((wall as u8, self.walls[wall]));
                    }
                }
            }
            boundary.sort_unstable();
            faces.push(Face {
                boundary,
                cells: queue[..tail].iter().map(|i| *i as u8).collect(),
            });
        }
        faces
    }
}

fn neighbors(cell: usize) -> [(usize, Option<usize>); 4] {
    let (x, y) = (cell % SIDE, cell / SIDE);
    let corner = y * (SIDE + 1) + x;
    [
        (corner * 2, cell.checked_sub(SIDE)),
        ((corner + 1) * 2 + 1, (x + 1 < SIDE).then_some(cell + 1)),
        (
            (corner + SIDE + 1) * 2,
            (y + 1 < SIDE).then_some(cell + SIDE),
        ),
        (corner * 2 + 1, (x > 0).then(|| cell - 1)),
    ]
}

pub(crate) struct Face {
    pub boundary: Vec<(u8, u8)>,
    pub cells: Vec<u8>,
}
