const radial = document.getElementById('radial');
const ring = document.getElementById('ring');
const center = document.getElementById('center');

let labels = [];

function layout(selected) {
    ring.querySelectorAll('.item').forEach((el) => el.remove());

    const count = labels.length;
    const step = 360 / count;
    const radius = 160;
    const cx = 160; // ring is 320x320 (440 - 2*60 inset)
    const cy = 160;

    labels.forEach((label, i) => {
        const angle = ((i * step - 90) * Math.PI) / 180; // item 1 at top, clockwise
        const el = document.createElement('div');
        el.className = 'item' + (i + 1 === selected ? ' selected' : '');
        el.textContent = label;
        el.style.left = cx + radius * Math.cos(angle) + 'px';
        el.style.top = cy + radius * Math.sin(angle) + 'px';
        ring.appendChild(el);
    });

    center.textContent = labels[selected - 1] || '';
}

window.addEventListener('message', ({ data }) => {
    if (data.action === 'show') {
        labels = data.items;
        layout(data.selected);
        radial.classList.remove('hidden');
    } else if (data.action === 'update') {
        layout(data.selected);
    } else if (data.action === 'hide') {
        radial.classList.add('hidden');
    }
});
