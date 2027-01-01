const draft = document.querySelector('#body');
const preview = document.querySelector('#preview');
const message = document.querySelector('#status');
const modes = document.querySelector('#modes');
const wide = matchMedia('(min-width: 1024px)');
let mode = 'editor';
let timer;
let request;

function cancel() {
  clearTimeout(timer);
  request?.abort();
  request = null;
}

async function refresh() {
  cancel();
  const source = draft.value;
  if (!source) {
    message.textContent = 'Start writing to preview your note.';
    preview.replaceChildren();
    return;
  }
  const current = request = new AbortController();
  const timeout = setTimeout(() => current.abort(), 5000);
  try {
    const response = await fetch('/preview', {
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
draft.addEventListener('input', event => {
  if (mode !== 'split') return;
  cancel();
  if (!event.isComposing) timer = setTimeout(refresh, 250);
});
draft.addEventListener('compositionend', () => {
  if (mode === 'split') refresh();
});
modes.hidden = false;
