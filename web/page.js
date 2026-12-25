// Lists the modules of this server. Looking only: installing happens in the headset.
// Names and descriptions come from modules, so they are only ever set as text.
const $ = (id) => document.getElementById(id);
const day = (s) => s.split("-").reverse().map(Number).join(".");
const now = new Date();
const today = [now.getFullYear(), now.getMonth() + 1, now.getDate()].map((n) => String(n).padStart(2, "0")).join("-");
const expired = (m) => m.expires !== null && m.expires < today;
const file = (m) => `${encodeURIComponent(m.id)}-${encodeURIComponent(m.version)}.png`;
const pcOnly = (m) => m.needs.includes("compute");
const LOOKS = { lack: "Klavierlack", neon: "Tokyo Neon" };  // the ones of the app's menu
let all = [], chosen = "", questOnly = false;

function add(parent, tag, text) {
	const e = parent.appendChild(document.createElement(tag));
	if (text !== undefined) e.textContent = text;
	return e;
}

function wear(look) {
	document.documentElement.dataset.look = look;
	for (const id in LOOKS) $(id).setAttribute("aria-pressed", id === look);
	localStorage.setItem("look", look);
}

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
		["Autor", m.author], ["Version", m.version], ["Veröffentlicht", day(m.published)],
		["Läuft ab", m.expires === null ? "nie" : (expired(m) ? "abgelaufen am " : "") + day(m.expires)],
		["Läuft auf", pcOnly(m) ? "nur am PC" : "PC und Quest"], ["Größe", `${Math.max(1, Math.round(m.size / 1000))} KB`],
	]) {
		add($("facts"), "dt", what);
		add($("facts"), "dd", value);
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
	const answer = await fetch("catalog.json");
	if (!answer.ok) throw new Error(answer.status);
	const newest = new Map();
	for (const m of await answer.json()) {
		const old = newest.get(m.id);
		if (!old || m.version.localeCompare(old.version, "en", { numeric: true }) > 0) newest.set(m.id, m);
	}
	all = [...newest.values()].sort((a, b) => b.published.localeCompare(a.published) || a.name.localeCompare(b.name, "de"));
	chosen = location.hash.slice(1);
	fill();
	$("filter").hidden = false;
	$("note").hidden = all.length > 0;
	$("note").textContent = "Noch keine Module im Katalog.";
}

const worn = localStorage.getItem("look");
wear(worn in LOOKS ? worn : "lack");
for (const id in LOOKS) $(id).onclick = () => wear(id);
$("all").onclick = () => { questOnly = false; fill(); };
$("quest").onclick = () => { questOnly = true; fill(); };
load().catch(() => { $("note").textContent = "Der Katalog ist nicht erreichbar. Läuft der Modulserver noch?"; });
