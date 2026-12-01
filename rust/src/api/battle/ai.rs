use super::{BattlePhase, RiftBattle, FOLD, FOLD_POSITIONS, PASS, PLAY, PRINTS};

fn score(battle: &RiftBattle, player: usize) -> i16 {
    if battle.phase != BattlePhase::Fighting {
        return if battle.winner == player as i8 {
            20_000
        } else {
            -20_000
        };
    }
    let own = &battle.seats[player];
    let enemy = &battle.seats[1 - player];
    let lead = battle.lead(player);
    let defense = match battle.stage {
        0 => 3,
        1 => 8,
        _ => 5,
    };
    let shot = battle.fold_lead(player).map_or(0, |point| {
        let distance = point - lead;
        if distance > 0 {
            (8 - distance).max(0) * 2
        } else {
            -(8 + distance).max(0) * 2
        }
    });
    let echo_risk = battle.echo_lead(player).map_or(0, |point| {
        let distance = lead - point;
        if distance > 0 {
            distance.min(7) - 8
        } else {
            0
        }
    });
    (own.hp - enemy.hp) * 16
        + shot
        + echo_risk
        + lead / 2
        + own.shield.min(12) * defense
        + own.anchor * (defense + 3)
        - enemy.anchor * 4
        - enemy.shield * 4
}

pub(super) fn choose(battle: &RiftBattle, player: usize) -> (u8, u8) {
    let mut best = (score(battle, player), (PASS, 0));
    let mut frontier = vec![(battle.clone(), None)];
    for depth in 1..=7 {
        let mut next = Vec::new();
        for (state, first) in frontier {
            let seat = &state.seats[player];
            let mut seen = [false; PRINTS.len()];
            let mut actions = Vec::with_capacity(seat.hand.len() + 1);
            for (slot, &id) in seat.hand.iter().enumerate() {
                let index = usize::from(id);
                if !seen[index] && PRINTS[index].cost <= state.energy {
                    actions.push((PLAY, slot as u8));
                    seen[index] = true;
                }
            }
            if state.energy > 0 {
                for (slot, position) in FOLD_POSITIONS.into_iter().enumerate() {
                    if state.can_fold(position) {
                        actions.push((FOLD, slot as u8));
                    }
                }
            }
            for (command, slot) in actions {
                let mut after = state.clone();
                if !after.act(player, command, slot) {
                    continue;
                }
                let start = first.unwrap_or((command, slot));
                let quality = score(&after, player) - depth;
                if quality > best.0 {
                    best = (quality, start);
                }
                if after.phase == BattlePhase::Fighting {
                    next.push((quality, after, Some(start)));
                }
            }
        }
        if next.is_empty() {
            break;
        }
        next.sort_by_key(|entry| std::cmp::Reverse(entry.0));
        frontier = next
            .into_iter()
            .take(8)
            .map(|(_, state, first)| (state, first))
            .collect();
    }
    best.1
}
