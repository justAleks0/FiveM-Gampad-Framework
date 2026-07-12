const phone = document.getElementById('phone');
const screenEl = document.getElementById('screen');
const clockEl = document.getElementById('clock');
const hintEl = document.getElementById('hint');
const numberEl = document.getElementById('carrier');

function el(tag, cls, text) {
    const e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text !== undefined) e.textContent = text;
    return e;
}

function money(n) {
    return '$' + Math.floor(n || 0).toLocaleString('en-US');
}

function renderHome(s) {
    const grid = el('div', 'grid');
    s.apps.forEach((app, i) => {
        const cell = el('div', 'app' + (i === s.sel ? ' sel' : ''));
        cell.appendChild(el('div', 'glyph', app.icon));
        cell.appendChild(el('div', 'name', app.label));
        grid.appendChild(cell);
    });
    screenEl.appendChild(grid);
}

function renderList(s) {
    screenEl.appendChild(el('div', 'title', s.title));
    const list = el('div', 'list');
    s.items.forEach((item, i) => {
        const row = el('div', 'row' + (i === s.sel ? ' sel' : '') + (item.unread ? ' unread' : ''));
        row.appendChild(el('div', 'rlabel', item.label));
        if (item.sub) row.appendChild(el('div', 'rsub', item.sub));
        list.appendChild(row);
    });
    screenEl.appendChild(list);
}

function infoCard(k, v) {
    const card = el('div', 'card');
    card.appendChild(el('span', 'k', k));
    card.appendChild(el('span', 'v', v));
    return card;
}

function renderMe(s) {
    const wrap = el('div', 'me' + (s.expanded ? ' compact' : ''));

    const avatar = el('div', 'avatar');
    if (s.portrait && s.portrait.txd) {
        const img = el('img', 'portrait');
        img.src = `https://nui-img/${s.portrait.txd}/${s.portrait.txd}?v=${s.portrait.version}`;
        avatar.appendChild(img);
    } else {
        avatar.textContent = '🙂';   // shown briefly until the headshot is ready
    }
    wrap.appendChild(avatar);
    wrap.appendChild(el('div', 'mename', s.name || 'Me'));

    const cards = el('div', 'cards');
    cards.appendChild(infoCard('Number', s.number || '—'));
    cards.appendChild(infoCard('Wallet', money(s.balance)));
    if (s.info) s.info.forEach((row) => cards.appendChild(infoCard(row.k, row.v)));
    wrap.appendChild(cards);

    screenEl.appendChild(wrap);
}

function renderThread(s) {
    screenEl.appendChild(el('div', 'title', s.title));
    const box = el('div', 'thread');
    if (!s.messages || s.messages.length === 0) {
        box.appendChild(el('div', 'empty', 'No messages yet.\nPress A to write one.'));
    } else {
        s.messages.forEach((m) => {
            box.appendChild(el('div', 'bubble ' + (m.out ? 'out' : 'in'), m.text));
        });
    }
    screenEl.appendChild(box);
    // Keep the latest message in view
    requestAnimationFrame(() => { box.scrollTop = box.scrollHeight; });
}

function render(data) {
    const s = data.screen;
    clockEl.textContent = data.clock || '';
    numberEl.textContent = data.number || 'GP';
    hintEl.textContent = s.hint || '';
    screenEl.style.background = data.wallpaper || '#0b1220';
    screenEl.innerHTML = '';

    if (s.type === 'home') renderHome(s);
    else if (s.type === 'list') renderList(s);
    else if (s.type === 'me') renderMe(s);
    else if (s.type === 'thread') renderThread(s);
}

window.addEventListener('message', ({ data }) => {
    if (data.action === 'render') {
        render(data);
        phone.classList.remove('hidden');
    } else if (data.action === 'hide') {
        phone.classList.add('hidden');
    }
});
