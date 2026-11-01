// Liest die öffentlich sichtbaren Saisonmanager-Daten im normalen Seitenkontext.
// Einsatz: https://saisonmanager.de im Browser öffnen, dieses Skript dort ausführen.
// Nacheinander, nie parallel, rund ein Abruf pro Sekunde. Bei 401/403 stoppt der Lauf:
// Diese Sperre wird nicht umgangen, weder per curl noch mit Sitzungsdaten außerhalb der Seite.
// Schon hier fallen Schiedsrichter, Trainer, Adressen und Geschlecht weg. Jugendspieler werden
// in Spielberichten nur als Kennung geführt, ohne Namen. Geburtsdaten liefert die Seite nicht.
//
// Ablauf: H.leagues(liste) und H.games(liste) füllen die Warteschlange, H.loop() arbeitet sie ab.
// H.drain(n) liefert bis zu n Zeichen als Text (eine Zeile je Datensatz), H.ack() löscht sie.
// Die Rückgabe großer Blöcke speichert das Werkzeug als Datei, pack_raw.py liest sie ein.
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const H = (window.H = { q: [], res: [], n: 0, err: [], run: true, delay: 1000, t0: Date.now(), stop: null, pending: 0 });

const fSched = (l, d) => 'S\t' + l.s + '\t' + l.id + '\t' + JSON.stringify((d || []).map((g) => [
	g.game_id, g.date, g.game_day, g.home_team_id, g.guest_team_id, g.home_team_club_id, g.guest_team_club_id,
	g.home_team_name, g.guest_team_name, g.result ? g.result.home_goals : null, g.result ? g.result.guest_goals : null,
	g.result && g.result.overtime ? 1 : 0, g.result && g.result.forfait ? 1 : 0, g.result && g.result.postfix ? g.result.postfix.short : '',
	g.state, g.ended ? 1 : 0, g.series_title || '']));
const fScor = (l, d) => 'C\t' + l.s + '\t' + l.id + '\t' + JSON.stringify((d || []).map((p) => [
	p.player_id, p.first_name, p.last_name, p.team_id, p.team_name, p.games, p.goals, p.assists, p.penalty_2, p.penalty_2and2,
	p.penalty_5, p.penalty_10, p.penalty_ms1, p.penalty_ms2, p.penalty_ms3, p.penalty_ms_full, p.penalty_ms_tech]));
const fTab = (l, d) => 'T\t' + l.s + '\t' + l.id + '\t' + JSON.stringify((d || []).map((t) => [
	t.team_id, t.team_name, t.position, t.games, t.won, t.won_ot, t.lost_ot, t.lost, t.draw, t.goals_scored, t.goals_received,
	t.points, t.point_corrections, t.group_identifier || '']));

// Spielbericht: Aufstellung, Startsechs, Tore, Strafen. Jugendspieler ohne Namen.
function fRep(g) {
	const side = (s) => (g.players && g.players[s] ? g.players[s] : []).map((p) => (p.youth
		? [p.player_id, p.trikot_number, p.position === 'Tor' ? 1 : 0, 1]
		: [p.player_id, p.trikot_number, p.position === 'Tor' ? 1 : 0, 0, p.player_firstname, p.player_name, p.captain ? 1 : 0]));
	const start = (s) => (g.starting_players && g.starting_players[s] ? g.starting_players[s] : []).map((p) => [p.player_id, p.position]);
	const ev = (g.events || []).map((e) => (e.event_type === 'goal'
		? ['g', e.event_team === 'home' ? 0 : 1, e.period, e.time, e.number, e.assist, e.goal_type]
		: ['p', e.event_team === 'home' ? 0 : 1, e.period, e.time, e.number, e.penalty_type, e.penalty_reason]));
	return 'R\t' + g.id + '\t\t' + JSON.stringify({ id: g.id, l: g.league_id, d: g.date, a: g.audience, h: side('home'), g: side('guest'),
		sh: start('home'), sg: start('guest'), e: ev, r: g.result ? [g.result.home_goals, g.result.guest_goals, g.result.overtime ? 1 : 0, g.result.forfait ? 1 : 0] : null });
}

H.leagues = (list) => {
	for (const l of list) {
		H.q.push({ u: `/api/v2/leagues/${l.id}/schedule.json`, f: (d) => fSched(l, d) });
		H.q.push({ u: `/api/v2/leagues/${l.id}/scorer.json`, f: (d) => fScor(l, d) });
		if (l.type === 'league') H.q.push({ u: `/api/v2/leagues/${l.id}/table.json`, f: (d) => fTab(l, d) });
	}
};
H.games = (ids) => {
	for (const id of ids) H.q.push({ u: `/api/v2/games/${id}.json`, f: fRep });
};
H.loop = async () => {
	H.running = true;
	while (H.q.length && H.run) {
		const j = H.q[0];
		let r;
		try {
			r = await fetch(j.u, { credentials: 'same-origin' });
		} catch (e) {
			H.err.push('net ' + j.u);
			await sleep(8000);
			j.t = (j.t || 0) + 1;
			if (j.t > 3) H.q.shift();
			continue;
		}
		if (r.status === 401 || r.status === 403) {
			H.run = false;
			H.stop = r.status + ' ' + j.u;
			break;
		}
		if (r.status === 429 || r.status >= 500) {
			H.err.push(r.status + ' ' + j.u);
			await sleep(30000);
			j.t = (j.t || 0) + 1;
			if (j.t > 3) H.q.shift();
			continue;
		}
		if (!r.ok) {
			H.err.push(r.status + ' ' + j.u);
			H.q.shift();
			await sleep(H.delay);
			continue;
		}
		try {
			H.res.push(j.f(await r.json()));
		} catch (e) {
			H.err.push('parse ' + j.u + ' ' + e);
		}
		H.q.shift();
		H.n++;
		await sleep(H.delay);
	}
	H.running = false;
};
H.drain = (max) => {
	let c = 0, k = 0;
	while (k < H.res.length && c < max) {
		c += H.res[k].length + 1;
		k++;
	}
	H.pending = k;
	return H.res.slice(0, k).join('\n');
};
H.ack = () => {
	H.res.splice(0, H.pending);
	H.pending = 0;
};
H.status = () => ({ n: H.n, left: H.q.length, buf: H.res.length, errs: H.err.length, stop: H.stop, running: H.running });
