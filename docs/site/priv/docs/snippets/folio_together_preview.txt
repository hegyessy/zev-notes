const draft = document.querySelector('#body');
const preview = document.querySelector('#preview');
const message = document.querySelector('#status');
const modes = document.querySelector('#modes');
const wide = matchMedia('(min-width: 1024px)');
let mode = 'editor';
let timer;
let request;
// Ignore late replies after the writer has moved on to a newer draft.
let ticket = 0;
let composing = false;
const live = document.querySelector('#formatter [data-zev-live]');

function useLive(source) {
  if (live?.dataset.zevState !== 'connected') return false;
  const copy = live.querySelector('#copy');
  if (!copy || new TextEncoder().encode(source).length > 65536) return false;
  live.querySelector('#ticket').value = String(ticket);
  copy.value = source;
  copy.dispatchEvent(new Event('input', { bubbles: true }));
  return true;
}

live?.addEventListener('zev:updated', () => {
  const result = live.querySelector('[data-ticket]');
  if (!result || result.dataset.ticket !== String(ticket) || mode === 'editor' || composing) return;
  clearTimeout(timer);
  request?.abort();
  request = null;
  preview.replaceChildren(...result.cloneNode(true).childNodes);
  message.textContent = '';
});

let ended = false;
for (const root of document.querySelectorAll('[data-zev-live]')) {
  function checkAccess() {
    if (root.dataset.zevState !== 'ended') return;
    ended = true;
    select('editor');
    if (modes.contains(document.activeElement)) draft.focus();
    modes.hidden = true;
  }
  root.addEventListener('zev:ended', checkAccess);
  checkAccess();
}

function cancel() {
  ticket++;
  clearTimeout(timer);
  request?.abort();
  request = null;
}

function refresh() {
  cancel();
  const source = draft.value;
  if (!source) {
    message.textContent = 'Start writing to preview your note.';
    preview.replaceChildren();
    return;
  }
  if (composing) return;
  if (useLive(source)) {
    timer = setTimeout(() => fallback(source), 1500);
  } else {
    fallback(source);
  }
}

// A disconnected stream or a slow response must never block the editor.
async function fallback(source) {
  const current = request = new AbortController();
  const timeout = setTimeout(() => current.abort(), 5000);
  try {
    const response = await fetch(draft.form.dataset.base + '/preview', {
      method: 'POST',
      redirect: 'error',
      body: new URLSearchParams({ csrf: draft.form.elements.csrf.value, body: source }),
      signal: current.signal,
    });
    if (!response.ok) throw new Error();
    const result = await response.json();
    if (current !== request || source !== draft.value) return;
    if (typeof result.html !== 'string') throw new Error();
    // Only the fixed tags and escaped values from folio_markdown belong here.
    preview.innerHTML = result.html;
    message.textContent = '';
  } catch {
    if (current !== request || source !== draft.value) return;
    const plain = document.createElement('pre');
    plain.textContent = source;
    preview.replaceChildren(plain);
    message.textContent = 'Preview unavailable. Showing Markdown source.';
  } finally {
    clearTimeout(timeout);
  }
}

function select(next) {
  mode = next === 'split' && !wide.matches ? 'editor' : next;
  for (const button of modes.querySelectorAll('button')) {
    button.setAttribute('aria-pressed', String(button.value === mode));
  }
  draft.form.dataset.mode = mode;
  document.querySelector('#source').hidden = mode === 'preview';
  document.querySelector('#reading').hidden = mode === 'editor';
  if (mode === 'editor') {
    cancel();
    preview.replaceChildren();
    message.textContent = '';
  } else {
    refresh();
  }
}

modes.addEventListener('click', event => {
  if (event.target.matches('button')) select(event.target.value);
});
function layout() {
  const split = modes.querySelector('[value="split"]');
  if (!wide.matches && mode === 'split') select('editor');
  if (!wide.matches && document.activeElement === split) {
    modes.querySelector('[value="editor"]').focus();
  }
  split.hidden = !wide.matches;
}
wide.addEventListener('change', layout);
layout();
draft.addEventListener('folio:remote', () => {
  if (!ended && mode !== 'editor') refresh();
});
draft.addEventListener('folio:compare', () => {
  if (mode === 'preview') select('editor');
});
draft.addEventListener('compositionstart', () => {
  composing = true;
  cancel();
});
draft.addEventListener('input', event => {
  if (mode !== 'split') return;
  cancel();
  if (!composing && !event.isComposing) timer = setTimeout(refresh, 250);
});
draft.addEventListener('compositionend', () => {
  composing = false;
  if (mode === 'split') refresh();
});
modes.hidden = ended;
