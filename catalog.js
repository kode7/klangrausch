// What both pages need from the catalog. Names and descriptions come from modules, so they are only ever set as text.
const $ = (id) => document.getElementById(id);
const file = (m) => `${encodeURIComponent(m.id)}-${encodeURIComponent(m.version)}.png`;

function add(parent, tag, text) {
	const e = parent.appendChild(document.createElement(tag));
	if (text !== undefined) e.textContent = text;
	return e;
}

// The newest version of every module, latest first.
async function catalog() {
	const answer = await fetch("catalog.json");
	if (!answer.ok) throw new Error(answer.status);
	const newest = new Map();
	for (const m of await answer.json()) {
		const old = newest.get(m.id);
		if (!old || m.version.localeCompare(old.version, "en", { numeric: true }) > 0) newest.set(m.id, m);
	}
	return [...newest.values()].sort((a, b) => b.published.localeCompare(a.published) || a.name.localeCompare(b.name, "de"));
}
