const slug = location.pathname.match(/^\/g\/([a-z-]+)\//)?.[1] || document.documentElement.dataset.coinGame;
const titles = {
  wheel: 'عجلة الحظ', 'golden-dragon': 'التنين الذهبي',
  'lucky-fruit': 'الفواكه المحظوظة', 'royal-gem-wheel': 'عجلة الجواهر',
};
const backgrounds = {
  wheel: '', 'golden-dragon': './art/palace.webp',
  'lucky-fruit': './sky-orchard.svg', 'royal-gem-wheel': './assets/hall.webp',
};
const gemIds = ['ruby','sapphire','emerald','amethyst','citrine','opal','aquamarine','tourmaline'];
const $ = id => document.getElementById(id);
const table = new Map();
const endpoint = '/arcade/coin';
let state, at = 0, loadInFlight = false, sending = false, uncertain = null;
let lastHistory = '';
document.querySelector('h1').textContent = titles[slug] || 'VoiceUp';
if (backgrounds[slug]) document.querySelector('main').style.setProperty('--art', 'url(' + backgrounds[slug] + ')');

const art = id => slug === 'royal-gem-wheel' ? './assets/g'+gemIds.indexOf(id)+'.webp'
  : slug === 'lucky-fruit' || slug === 'golden-dragon' ? './art/'+id+'.webp' : null;

function accept(next) {
  if (next.currency !== 'COIN' || next.slug !== slug || next.serverTimeMs < (state?.serverTimeMs ?? 0)) return;
  at = performance.now();
  state = next;
  for (const option of state.options) {
    if (table.has(option.id)) continue;
    const button = document.createElement('button');
    button.type = 'button';
    const uri = art(option.id);
    if (uri) {
      const picture = document.createElement('img');
      picture.alt = '';
      picture.src = uri;
      button.append(picture);
    }
    const label = document.createElement('span');
    label.textContent = option.label + ' ×' + option.multiplier;
    const stake = document.createElement('small');
    button.append(label, stake);
    button.addEventListener('click', () => submit(option.id));
    $('options').append(button);
    table.set(option.id, {button, stake, label:option.label});
  }
  paint();
}
function paint() {
  if (!state) return;
  const { round, player } = state;
  const left = Math.max(0, Math.ceil((round.closesAt - state.serverTimeMs - (performance.now() - at))/1000));
  const allowed = left > 0 && !sending && !uncertain && /^[1-9][0-9]{0,13}$/.test($('amount').value.trim());
  $('balance').textContent = player.balance + ' COIN';
  $('phase').textContent = left ? 'إغلاق الرهان خلال '+left+' ث' : 'انتظر الجولة التالية';
  $('result').textContent = round.outcome ? 'النتيجة · '+(table.get(round.outcome)?.label ?? '—') : '';
  const stakes = new Map(player.bets.map(bet => [bet.selection, bet.amount]));
  for (const [id, cell] of table) {
    cell.button.disabled = !allowed;
    cell.button.classList.toggle('winner', id === round.outcome);
    cell.stake.textContent = stakes.get(id) ? stakes.get(id)+' COIN' : '';
  }
  const history = JSON.stringify(player.history);
  if (history !== lastHistory) {
    lastHistory = history;
    $('history').replaceChildren(...player.history.map(r => {
      const item = document.createElement('li');
      item.textContent = 'جولة '+r.round_id+' · رهان '+r.stake+' · عائد '+r.payout+' COIN';
      return item;
    }));
  }
  $('retry').hidden = !uncertain;
  $('retry').disabled = sending;
}
async function refresh() {
  if (loadInFlight || sending || document.hidden) return;
  loadInFlight = true;
  try {
    const response = await fetch(endpoint,{cache:'no-store',credentials:'same-origin',redirect:'error',signal:AbortSignal.timeout(8000)});
    if (!response.ok) throw Error();
    accept(await response.json());
  } catch {
    if (!state) $('phase').textContent = 'تعذّر الاتصال. افتح اللعبة من VoiceUp.';
  } finally {loadInFlight=false;}
}
async function submit(selection) {
  if (sending || !state || (uncertain && selection)) return;
  const amount = $('amount').value.trim();
  if (selection && !/^[1-9][0-9]{0,13}$/.test(amount)) return;
  const bet = uncertain ?? { key: crypto.randomUUID(), body:{ roundId:state.round.id, amount,selection } };
  sending = true;
  $('message').textContent = '';
  paint();
  try {
    const response = await fetch(endpoint+'/bet',{
      cache:'no-store', credentials:'same-origin',redirect:'error',method:'POST',
      signal:AbortSignal.timeout(10000),
      headers:{'Content-Type':'application/json','Idempotency-Key':bet.key},body:JSON.stringify(bet.body),
    });
    const data = await response.json();
    if (response.status >= 500 || response.status === 401) throw Error();
    uncertain = null;
    if (response.ok) {
      accept(data);
      $('message').textContent = 'سُجّل رهان '+bet.body.amount+' COIN';
    } else {
      $('message').textContent = data.error === 'insufficient_funds' ? 'رصيدك لا يكفي'
        : ['stale_round','betting_closed'].includes(data.error) ? 'أُغلقت الجولة' : 'لم يُقبل الرهان';
    }
  } catch {
    uncertain = bet;
    $('message').textContent = 'لم يصل تأكيد الرهان. تحقّق من الطلب نفسه.';
  } finally {sending=false;paint();}
}
$('retry').onclick = () => submit(null);
$('amount').addEventListener('input', paint);
document.addEventListener('visibilitychange', refresh);
setInterval(paint, 300);
setInterval(refresh, 2000);
refresh();
