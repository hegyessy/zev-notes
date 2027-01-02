// Compare against the version both writers started from.
function combine(before, mine, theirs) {
  if (mine === before || mine === theirs) return theirs;
  if (theirs === before) return mine;
  return null;
}

function reconcile(before, mine, theirs) {
  if (!before) return null;
  const title = combine(before.title, mine.title, theirs.title);
  const tags = combine(before.tags, mine.tags, theirs.tags);
  if (title === null || tags === null) return null;
  let body = combine(before.body, mine.body, theirs.body);
  if (body === null) {
    const original = before.body.split('\n');
    const left = mine.body.split('\n');
    const right = theirs.body.split('\n');
    if (original.length !== left.length || original.length !== right.length) return null;
    const lines = original.map((line, i) => combine(line, left[i], right[i]));
    if (lines.includes(null)) return null;
    body = lines.join('\n');
  }
  return { title, tags, body };
}

// Map the unchanged edges of a replacement, in browser selection units.
function offset(old, next, pos) {
  let start = 0;
  while (start < old.length && old[start] === next[start]) start++;
  let end = old.length;
  const delta = next.length - old.length;
  while (end > start && end + delta > start && old[end - 1] === next[end + delta - 1]) end--;
  if (pos < start) return pos;
  return pos >= end ? pos + delta : Math.min(pos, end + delta);
}

function apply(field, next) {
  const old = field.value;
  if (old === next) return;
  const a = old.split('\n');
  const b = next.split('\n');
  function map(pos) {
    if (a.length !== b.length) return offset(old, next, pos);
    let line = 0, shift = 0;
    while (pos > a[line].length) {
      pos -= a[line].length + 1;
      shift += b[line++].length + 1;
    }
    return shift + offset(a[line], b[line], pos);
  }
  const {selectionStart, selectionEnd, selectionDirection, scrollTop, scrollLeft} = field;
  field.value = next;
  field.setSelectionRange(map(selectionStart), map(selectionEnd), selectionDirection);
  field.scrollTop = scrollTop;
  field.scrollLeft = scrollLeft;
}

const form = document.querySelector('#body').form;
const base = form.dataset.base;
const button = form.querySelector('[type="submit"]');
const status = document.querySelector('#save-status');

if (button && status) {
  let timer;
  let due;
  let pending = false;
  let saving = false;
  let composing = false;
  let paused = false;

  const revision = form.elements.revision;
  const title = form.elements.title;
  const tags = form.elements.tags;
  const body = form.elements.body;
  const panel = document.querySelector('#compare');
  const resolve = document.querySelector('#resolve');
  const retry = document.querySelector('#retry');
  const people = document.querySelector('.people [data-zev-live]');
  let ancestor = document.querySelector('#message') ? null : {
    title: title.defaultValue, tags: tags.defaultValue, body: body.defaultValue,
  };
  let normalized;
  let conflict;
  let reviewingAgain = false;
  let stale = false;
  let reading = false;
  let activeRead;
  let away = false;
  let requested = false;
  let nextRead = 0;
  let readTimer;
  let marker;
  let generation = 0;

  let manualOnly = false;
  let uncertain = false;
  const copies = window.folioDrafts?.(form, (text, unconfirmed) => {
    uncertain = unconfirmed;
    copies.lock();
    generation++;
    const saved = {...ancestor, tag_text: ancestor.tags, revision: revision.value};
    apply(title, text.title);
    apply(tags, text.tags);
    apply(body, text.body);
    body.dispatchEvent(new Event('folio:remote'));
    body.dispatchEvent(new Event('folio:compare'));
    body.focus();
    window.addEventListener('beforeunload', warn);
    pending = true;
    if (revision.value) {
      compare(saved);
      announce('Local draft. Review both versions before saving.');
    } else {
      manualOnly = true;
      announce('Local draft. Choose Save note when ready.');
    }
  });

  function draft() {
    return { title: title.value, tags: tags.value, body: body.value };
  }

  function compare(saved) {
    copies?.lock();
    conflict = saved.revision;
    clearTimeout(timer);
    button.setAttribute('aria-disabled', 'true');
    document.querySelector('#saved-title').textContent = saved.title;
    document.querySelector('#saved-tags').textContent = saved.tag_text;
    document.querySelector('#saved-body').textContent = saved.body;
    panel.hidden = false;
    body.dispatchEvent(new Event('folio:compare'));
    window.addEventListener('beforeunload', warn);
    resolve.removeAttribute('aria-disabled');
    if (reviewingAgain && !document.activeElement.matches('input, textarea')) {
      document.querySelector('#saved-heading').focus();
    }
    reviewingAgain = false;
    announce('Edits overlap. Autosave paused.');
  }

  function receive(saved) {
    if (!saved.revision || typeof saved.revision !== 'string') throw new Error();
    if (saved.revision === revision.value) {
      if (stale) throw new Error();
      if (status.textContent === 'Could not check for changes.') announce('Checked for changes.');
      return;
    }
    const theirs = { title: saved.title, tags: saved.tag_text, body: saved.body };
    if (!Object.values(theirs).every(value => typeof value === 'string')) throw new Error();
    // Keep the spelling the writer submitted, including a trailing comma.
    // An unrelated remote edit must not turn normalization into a local edit.
    const canonical = { title: saved.title, tags: saved.tag_text };
    let unfinished = false;
    if (ancestor && normalized) {
      for (const key of ['title', 'tags']) {
        if (theirs[key] === normalized[key]) theirs[key] = ancestor[key];
        else if (ancestor[key] !== normalized[key] && /[,\s]$/.test(ancestor[key]) &&
                 document.activeElement === form.elements[key]) {
          unfinished = true;
        }
      }
    }
    const merged = unfinished ? null : reconcile(ancestor, draft(), theirs);
    stale = false;
    if (!merged) {
      compare(saved);
      return;
    }
    apply(title, merged.title);
    apply(tags, merged.tags);
    const changedBody = body.value !== merged.body;
    apply(body, merged.body);
    if (changedBody) body.dispatchEvent(new Event('folio:remote'));
    ancestor = theirs;
    normalized = canonical;
    revision.value = saved.revision;
    button.removeAttribute('aria-disabled');
    pending = Object.keys(merged).some(key => merged[key] !== theirs[key]);
    if (pending) copies?.record(draft(), uncertain);
    else copies?.saved();
    if (pending) {
      window.addEventListener('beforeunload', warn);
      due ??= performance.now() + 2000;
      schedule();
    } else {
      window.removeEventListener('beforeunload', warn);
      clearErrors();
      announce('Updated from notebook');
    }
  }

  function requestRead() {
    if (!revision.value || paused) return;
    requested = true;
    queueRead();
  }

  function queueRead() {
    if (away || !requested || reading || saving || composing || paused || conflict || readTimer) return;
    readTimer = setTimeout(read, Math.max(0, nextRead - performance.now()));
  }

  async function read() {
    readTimer = null;
    if (away || saving || composing || paused || conflict) return;
    reading = true;
    requested = false;
    nextRead = performance.now() + 750;
    const started = generation;
    const controller = new AbortController();
    activeRead = controller;
    const timeout = setTimeout(() => controller.abort(), 5000);
    try {
      const response = await fetch(form.action.replace(/\/edit$/, '/current'), {
        method: 'POST', redirect: 'error', signal: controller.signal,
        body: new URLSearchParams({ csrf: form.elements.csrf.value, revision: revision.value }),
      });
      if (paused) return;
      if ([403, 404].includes(response.status)) {
        pause('Saving stopped. Copy your draft and check the notebook.');
        return;
      }
      if (!response.ok) throw new Error();
      const saved = await response.json();
      if (paused) return;
      if (generation !== started || composing) {
        requested = true;
        return;
      }
      if (document.activeElement === retry) {
        body.dispatchEvent(new Event('folio:compare'));
        body.focus();
      }
      retry.hidden = true;
      receive(saved);
    } catch {
      if (!paused && !away) {
        retry.hidden = false;
        if (stale) announce('Autosave paused. Check for changes to continue.');
        else if (!pending && !saving && !form.querySelector('[aria-invalid]')) {
          announce('Could not check for changes.');
        }
      }
    } finally {
      clearTimeout(timeout);
      activeRead = null;
      reading = false;
      queueRead();
    }
  }

  function notice() {
    const tick = people?.querySelector('[data-sync]')?.dataset.sync;
    if (!tick || tick === marker) return;
    marker = tick;
    requestRead();
  }

  function warn(event) {
    event.preventDefault();
    event.returnValue = true;
  }

  function announce(text) {
    if (status.textContent !== text) status.textContent = text;
  }

  function schedule() {
    clearTimeout(timer);
    if (manualOnly || paused || saving || stale || conflict || !pending) return;
    if (composing) {
      announce('Unsaved changes');
      return;
    }
    if (!form.elements.title.value.trim()) {
      announce('Add a title to save');
      return;
    }
    announce('Unsaved changes');
    timer = setTimeout(save, Math.max(0, due - performance.now()));
  }

  function changed() {
    copies?.lock();
    copies?.record(draft(), uncertain, saving);
    window.addEventListener('beforeunload', warn);
    pending = true;
    due = performance.now() + 2000;
    schedule();
  }

  function clearErrors() {
    document.querySelector('#message')?.remove();
    for (const field of form.querySelectorAll('[aria-invalid]')) {
      field.removeAttribute('aria-invalid');
      const ids = (field.getAttribute('aria-describedby') || '').replace(/message|save-status/g, '').trim();
      if (ids) field.setAttribute('aria-describedby', ids);
      else field.removeAttribute('aria-describedby');
    }
  }

  function pause(message) {
    clearTimeout(timer);
    paused = true;
    copies?.lock();
    clearTimeout(readTimer);
    if (document.activeElement === retry || panel.contains(document.activeElement)) {
      body.dispatchEvent(new Event('folio:compare'));
      body.focus();
    }
    retry.hidden = true;
    panel.hidden = true;
    button.setAttribute('aria-disabled', 'true');
    announce(message);
  }

  async function save(manual = false, resolving = false) {
    if (stale || (conflict && !resolving)) return;
    if (paused || saving || composing || (!manual && !resolving && !pending)) return;
    clearTimeout(timer);
    generation++;
    const sent = draft();
    copies?.lock();
    uncertain = true;
    copies?.record(sent, true, true);
    saving = true;
    due = null;
    resolve.setAttribute('aria-disabled', 'true');
    pending = false;
    button.setAttribute('aria-disabled', 'true');
    announce('Saving…');
    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), 10000);
    try {
      const fields = new URLSearchParams(new FormData(form));
      fields.set('autosave', 'yes');
      if (copies && !revision.value) fields.set('attempt', copies.attempt());
      if (resolving) fields.set('revision', conflict);
      const response = await fetch(form.action, {
        method: 'POST',
        body: fields,
        redirect: 'error',
        signal: controller.signal,
      });
      if (paused) return;
      if (response.status === 403) {
        pause('Save refused. Copy your draft and sign in again.');
        return;
      }
      if (response.status === 404) {
        pause('Note unavailable. Copy your draft before reopening the notebook.');
        return;
      }
      const result = await response.json();
      if (paused) return;
      if (response.status === 409 && !revision.value && /^[a-f0-9]{64}$/.test(result.existing)) {
        const link = document.querySelector('#existing');
        link.href = base + '/notes/' + result.existing;
        link.target = '_blank';
        link.rel = 'noopener';
        link.hidden = false;
        pause('This note was already created. Compare the saved note with your draft below.');
        link.focus();
        return;
      }
      if (response.status === 422 || response.status === 409) {
        uncertain = false;
        copies?.record(draft(), false);
      }
      if (response.status === 422) {
        if (resolving && pending) {
          announce('Save rejected. Review your changes and try again.');
        } else if (!pending) {
          clearErrors();
          announce(result.message);
          const field = document.getElementById(result.field);
          if (field) {
            field.setAttribute('aria-invalid', 'true');
            const ids = field.getAttribute('aria-describedby') || '';
            if (!ids.includes('save-status')) {
              field.setAttribute('aria-describedby', (ids + ' save-status').trim());
            }
            if (manual || resolving) {
              if (!field.offsetWidth) body.dispatchEvent(new Event('folio:compare'));
              field.focus();
            }
          }
        }
        return;
      }
      if (response.status === 409 && revision.value) {
        if (resolving) {
          // An explicit resolution may only replace the exact version reviewed.
          reviewingAgain = true;
          ancestor = null;
          conflict = null;
        }
        pending = true;
        due = performance.now() + 2000;
        stale = true;
        window.addEventListener('beforeunload', warn);
        announce('Checking for changes…');
        requestRead();
        return;
      }
      if (typeof result.title !== 'string' || typeof result.tag_text !== 'string' ||
          !response.ok || !/^[a-z0-9]+$/.test(result.slug ?? '') || !result.revision) {
        throw new Error();
      }
      if (resolving) {
        panel.hidden = true;
        conflict = null;
        if (!document.activeElement.matches('input, textarea')) {
          body.dispatchEvent(new Event('folio:compare'));
          body.focus();
        }
      }
      uncertain = false;
      manualOnly = false;
      revision.value = result.revision;
      ancestor = sent;
      normalized = { title: result.title, tags: result.tag_text };
      if (form.getAttribute('action') === base + '/new') {
        const edit = base + '/notes/' + result.slug + '/edit';
        form.dataset.slug = result.slug;
        form.action = edit;
        history.replaceState(null, '', edit);
        form.querySelector('h1').textContent = 'Edit note';
        document.title = 'Edit note · Folio';
        form.dispatchEvent(new Event('folio:created'));
        requestRead();
      }
      if (pending) copies?.record(draft(), false);
      else copies?.saved();
      clearErrors();
      if (!pending) {
        window.removeEventListener('beforeunload', warn);
        announce('Saved');
        if (manual && !document.querySelector('#files[data-busy="true"]')) {
          form.inert = true;
          location.assign(base + '/notes/' + result.slug);
        }
      }
    } catch {
      if (paused) return;
      copies?.record(draft(), true);
      // The server may have committed. Only an explicit review can retry.
      pause('Save unconfirmed. Copy this draft and check the notebook.');
    } finally {
      clearTimeout(timeout);
      saving = false;
      if (!stale) resolve.removeAttribute('aria-disabled');
      queueRead();
      if (!paused && !stale && !conflict) button.removeAttribute('aria-disabled');
      schedule();
    }
  }

  window.addEventListener('pagehide', () => {
    away = true;
    activeRead?.abort();
  });
  window.addEventListener('pageshow', () => {
    away = false;
    form.inert = false;
    queueRead();
  });
  form.addEventListener('compositionstart', () => {
    composing = true;
    clearTimeout(timer);
  });
  form.addEventListener('compositionend', () => {
    composing = false;
    queueRead();
    due = performance.now() + 2000;
    schedule();
  });
  form.addEventListener('input', changed);
  retry.addEventListener('click', requestRead);
  resolve.addEventListener('click', () => {
    if (conflict && form.reportValidity()) save(false, true);
  });
  people?.addEventListener('zev:updated', notice);
  notice();
  window.addEventListener('online', requestRead);
  window.addEventListener('pageshow', event => {
    if (event.persisted) requestRead();
  });
  form.addEventListener('submit', event => {
    event.preventDefault();
    save(true);
  });
  status.textContent = 'Autosave after 2s';
  for (const root of document.querySelectorAll('[data-zev-live]')) {
    function checkAccess() {
      if (root.dataset.zevState !== 'ended') return;
      document.querySelector('.people').hidden = true;
      pause('Saving stopped. Copy your draft and check the notebook.');
    }
    root.addEventListener('zev:ended', checkAccess);
    checkAccess();
  }
}
