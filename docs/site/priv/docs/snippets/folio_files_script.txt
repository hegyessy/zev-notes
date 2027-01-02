const files = document.querySelector('#files');
const form = document.querySelector('#body').form;

if (files) {
  const limit = Number(files.dataset.limit);
  const attach = files.querySelector('#attach');
  const pick = files.querySelector('#pick-file');
  const cancel = files.querySelector('#cancel-file');
  const progress = files.querySelector('#progress');
  const percent = files.querySelector('#percent');
  const status = files.querySelector('#file-status');
  const hint = files.querySelector('#file-hint');
  let active;
  let ended = false;

  function ready() {
    files.hidden = ended;
    attach.disabled = !form.elements.revision.value;
    hint.textContent = attach.disabled
      ? 'Save the note first.'
      : 'Up to ' + (limit / 1048576) + ' MiB each · 8 files per note';
  }

  function warn(event) {
    event.preventDefault();
    event.returnValue = true;
  }

  async function post(url, body, signal) {
    const response = await fetch(url, {
      method: 'POST', body, signal: signal || AbortSignal.timeout(30000), redirect: 'error',
      headers: { 'x-csrf-token': form.elements.csrf.value },
    });
    if (!response.ok) throw Object.assign(new Error(), { status: response.status });
    return response.json();
  }

  async function upload(file) {
    if (!file || active || ended || attach.disabled) return;
    if (file.size < 1 || file.size > limit) {
      status.textContent = 'Choose a nonempty file within the size limit.';
      return;
    }
    const url = form.action.replace(/\/edit$/, '/files');
    const controller = active = new AbortController();
    let item;
    let finishing = false;
    window.addEventListener('beforeunload', warn);
    files.dataset.busy = 'true';
    progress.max = file.size;
    progress.value = 0;
    progress.hidden = false;
    cancel.hidden = false;
    attach.hidden = true;
    cancel.focus();
    status.textContent = 'Uploading ' + file.name;
    try {
      const start = await post(url, new URLSearchParams({ filename: file.name, total: file.size }));
      if (!/^[0-9a-f]{32}$/.test(start.token) || !Number.isSafeInteger(start.chunk) || start.chunk < 1) {
        throw new Error();
      }
      item = url + '/' + start.token;
      for (let offset = 0; offset < file.size; offset += start.chunk) {
        const end = Math.min(file.size, offset + start.chunk);
        const bytes = file.slice(offset, end, 'application/octet-stream');
        const result = await post(item + '/parts/' + offset, bytes,
          AbortSignal.any([controller.signal, AbortSignal.timeout(30000)]));
        if (result.received !== end) throw new Error();
        progress.value = end;
        percent.textContent = Math.floor(end * 100 / file.size) + '%';
      }
      controller.signal.throwIfAborted();
      finishing = true;
      cancel.setAttribute('aria-disabled', 'true');
      status.textContent = 'Finishing ' + file.name;
      // A lost response can hide a successful commit. Only finish is safe to repeat.
      let saved;
      try {
        saved = await post(item + '/finish');
      } catch (error) {
        if (ended || (error.status && error.status < 500)) throw error;
        saved = await post(item + '/finish');
      }
      if (ended) return;
      const link = document.createElement('a');
      link.download = '';
      link.href = item;
      link.textContent = saved.filename;
      const li = document.createElement('li');
      li.append(link);
      files.querySelector('ul').append(li);
      status.textContent = 'Attached ' + saved.filename;
    } catch (error) {
      if (ended) return;
      if (finishing) {
        status.textContent = 'Attachment unconfirmed. Check the note before trying again.';
      } else {
        let cleaned = false;
        if (item) {
          try {
            await post(item + '/cancel');
            cleaned = true;
          } catch { /* The expiry worker will remove unfinished parts. */ }
        }
        if (controller.signal.aborted) status.textContent = cleaned ? 'Transfer cancelled.' : 'Transfer stopped.';
        else if (error.status === 409 && !item) status.textContent = 'Eight files or transfers already exist.';
        else if (error.status === 422) status.textContent = 'Check the filename and size.';
        else status.textContent = 'Transfer stopped. Check your connection and access.';
      }
    } finally {
      active = null;
      window.removeEventListener('beforeunload', warn);
      delete files.dataset.busy;
      percent.textContent = '';
      progress.hidden = true;
      attach.hidden = false;
      if (document.activeElement === cancel) attach.focus();
      cancel.hidden = true;
      cancel.removeAttribute('aria-disabled');
    }
  }

  attach.addEventListener('click', () => pick.click());
  pick.addEventListener('change', () => {
    const file = pick.files[0];
    pick.value = '';
    upload(file);
  });
  cancel.addEventListener('click', () => {
    if (!cancel.hasAttribute('aria-disabled')) active?.abort();
  });
  form.addEventListener('folio:created', ready);
  for (const root of document.querySelectorAll('[data-zev-live]')) {
    function check() {
      if (root.dataset.zevState !== 'ended') return;
      ended = true;
      active?.abort();
      if (files.contains(document.activeElement)) document.querySelector('#body').focus();
      files.hidden = true;
    }
    root.addEventListener('zev:ended', check);
    check();
  }
  ready();
}
