// Lists the modules of this server. Looking only: installing happens in the headset.
// Names and descriptions come from modules, so they are only ever set as text.
const day = (s) => s.split("-").reverse().map(Number).join(".");
const now = new Date();
const today = [now.getFullYear(), now.getMonth() + 1, now.getDate()].map((n) => String(n).padStart(2, "0")).join("-");
const expired = (m) => m.expires !== null && m.expires < today;
const pcOnly = (m) => m.needs.includes("compute");
let all = [], chosen = "", questOnly = false;

function show(m) {
	chosen = m.id;
	$("behind").src = file(m);
	$("behind").hidden = false;
	$("picture").src = file(m);
	$("picture").alt = `Vorschau von ${m.name}`;
	$("name").textContent = m.name.replace("-", "-\u200b");
	$("description").textContent = m.description;
	$("facts").replaceChildren();
	for (const [what, value] of [
		["Autor", m.author], ["Lizenz", m.license ?? "nicht angegeben"], ["Version", m.version], ["Veröffentlicht", day(m.published)],
		["Läuft ab", m.expires === null ? "nie" : (expired(m) ? "abgelaufen am " : "") + day(m.expires)],
		["Läuft auf", pcOnly(m) ? "nur am PC" : "PC und Quest"], ["Größe", `${Math.max(1, Math.round(m.size / 1000))} KB`],
	]) {
		add($("facts"), "dt", what);
		add($("facts"), "dd", value);
	}
	// Whose work it builds on. The address comes from a module, so only the web's own kind counts.
	for (const s of m.sources ?? []) {
		add($("facts"), "dt", s.use === "idea" ? "Idee nach" : "Baut auf");
		const dd = add($("facts"), "dd"), a = add(dd, "a", `„${s.title}“ von ${s.author}`);
		if (s.url.startsWith("https://")) a.href = s.url;
		a.rel = "noopener noreferrer";
		add(dd, "small", s.use === "idea" ? " eigener Code" : ` ${s.license}`);
	}
	for (const b of $("shelf").querySelectorAll("button")) b.setAttribute("aria-current", b.dataset.id === m.id);
	$("stage").hidden = false;
}

function fill() {
	const list = all.filter((m) => !questOnly || !pcOnly(m));
	$("shelf").replaceChildren();
	for (const m of list) {
		const li = add($("shelf"), "li"), b = add(li, "button"), img = add(b, "img");
		li.className = expired(m) ? "expired" : "";
		b.dataset.id = m.id;
		img.src = file(m);
		img.alt = "";
		add(b, "b", m.name);
		add(b, "small", expired(m) ? "Abgelaufen" : `Version ${m.version}`);
		b.onclick = () => {
			history.replaceState(null, "", "#" + m.id);
			show(m);
			scrollTo({ top: 0, behavior: matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth" });
		};
	}
	$("all").textContent = `Alle ${all.length}`;
	$("all").setAttribute("aria-pressed", !questOnly);
	$("quest").setAttribute("aria-pressed", questOnly);
	const m = list.find((m) => m.id === chosen) ?? list[0];
	$("stage").hidden = !m;
	if (m) show(m);
}

async function load() {
	all = await catalog();
	chosen = location.hash.slice(1);
	fill();
	$("filter").hidden = false;
	$("note").hidden = all.length > 0;
	$("note").textContent = "Noch keine Module im Katalog.";
}

$("note").hidden = false;
$("all").onclick = () => { questOnly = false; fill(); };
$("quest").onclick = () => { questOnly = true; fill(); };
load().catch(() => { $("note").hidden = false; $("note").textContent = "Der Katalog ist nicht erreichbar. Lade die Seite später noch einmal."; });
