// gp-vehiclehud NUI — receives one 'update' per frame from the Lua client and
// paints the gauges. No polling, no timers of its own.

const SPEEDO_C = 2 * Math.PI * 68;   // speedometer ring circumference
const MINI_C   = 2 * Math.PI * 34;   // fuel / engine ring circumference

const el = (id) => document.getElementById(id);
const hud       = el('hud');
const speedNum  = el('speed-num');
const speedUnit = el('speed-unit');
const speedVal  = document.querySelector('#speedo .value');
const gearEl    = el('gear');
const fuelVal   = el('fuel-val');
const fuelRing  = document.querySelector('#fuel .value');
const fuelBox   = el('fuel');
const engVal    = el('engine-val');
const engRing   = document.querySelector('#engine .value');
const engBox    = el('engine');
const beltBox   = el('belt');
const tape      = el('tape');
const headTxt   = el('heading-txt');
const streetTxt = el('street-txt');
const refuel    = el('refuel');
const refuelMsg = el('refuel-msg');
const refuelFill= el('refuel-fill');

// ---- build the compass tape once ------------------------------------
const PX_PER_DEG = 3;
const CARD = { 0: 'N', 45: 'NE', 90: 'E', 135: 'SE', 180: 'S', 225: 'SW', 270: 'W', 315: 'NW' };
(function buildTape() {
    // Two full turns so wrapping is seamless whichever way you spin.
    for (let d = 0; d <= 720; d += 15) {
        const m = document.createElement('span');
        const label = CARD[d % 360];
        m.className = label ? 'card' : 'tick';
        m.textContent = label || '·';
        m.style.position = 'absolute';
        m.style.left = (d * PX_PER_DEG) + 'px';
        m.style.transform = 'translateX(-50%)';
        m.style.width = '28px';
        tape.appendChild(m);
    }
    tape.style.width = (720 * PX_PER_DEG) + 'px';
})();

function ringOffset(circ, pct) {
    return circ * (1 - Math.max(0, Math.min(1, pct / 100)));
}

function paint(d) {
    // speed
    speedNum.textContent = d.speed;
    speedUnit.textContent = d.unit;
    speedVal.style.strokeDashoffset = ringOffset(SPEEDO_C, d.speedPct);
    gearEl.textContent = d.gear || '';

    // fuel
    fuelVal.textContent = Math.round(d.fuel);
    fuelRing.style.strokeDashoffset = ringOffset(MINI_C, d.fuel);
    fuelBox.dataset.state = d.fuel <= d.lowFuel ? 'bad' : (d.fuel <= d.lowFuel * 2 ? 'warn' : 'good');

    // engine health
    engVal.textContent = Math.round(d.engine);
    engRing.style.strokeDashoffset = ringOffset(MINI_C, d.engine);
    engBox.dataset.state = d.engine <= 25 ? 'bad' : (d.engine <= 55 ? 'warn' : 'good');

    // seatbelt
    beltBox.className = d.belt ? 'on' : 'off';

    // compass: bearing where increasing = clockwise, 0 = North
    const bearing = ((d.bearing % 360) + 360) % 360;
    const eff = bearing + 360; // use the middle copy of the doubled tape
    tape.style.transform = `translateX(${130 - eff * PX_PER_DEG}px)`;
    headTxt.textContent = d.heading;
    streetTxt.textContent = d.street || '';
}

window.addEventListener('message', (e) => {
    const d = e.data;
    switch (d.action) {
        case 'show':
            hud.classList.add('visible');
            break;
        case 'hide':
            hud.classList.remove('visible');
            refuel.className = '';
            break;
        case 'update':
            paint(d);
            break;
        case 'refuel':
            // states: hidden | prompt | pumping
            if (d.state === 'hidden') {
                refuel.className = '';
            } else if (d.state === 'prompt') {
                refuel.className = 'show';
                refuelMsg.innerHTML = d.msg;
            } else if (d.state === 'pumping') {
                refuel.className = 'show pumping';
                refuelMsg.innerHTML = d.msg;
                refuelFill.style.width = Math.max(0, Math.min(100, d.fuel)) + '%';
            }
            break;
    }
});
