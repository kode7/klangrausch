// The shelf of visuals on the first page. Without it the link below still leads to all of them.
catalog().then((all) => {
	for (const m of all) {
		const a = add(add($("shelf"), "li"), "a"), img = add(a, "img");
		a.href = "module.html#" + encodeURIComponent(m.id);
		img.src = file(m);
		img.alt = "";
		img.loading = "lazy";
		add(a, "b", m.name);
		add(a, "small", m.description);
	}
	const own = add(add($("shelf"), "li"), "a");
	own.className = "own";
	own.href = "https://github.com/kode7/klangrausch/blob/main/docs/module.md";
	add(own, "b", "Dein eigenes?");
	add(own, "small", "„Neues Modul“ in der App legt eins an, das schon läuft. Die Anleitung erklärt den Rest.");
}).catch(() => { $("shelf").hidden = true; });
