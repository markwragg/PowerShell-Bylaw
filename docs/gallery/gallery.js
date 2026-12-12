// The conversion gallery's index (ADR-0050): search and filters over index.json. Everything shown
// comes from policy definitions, third-party text, so it is set with textContent, never as HTML.
(function () {
  'use strict';
  var pageSize = 100;
  var shown = pageSize;
  var data = null;
  // The use-case preset chosen, if any: a protection goal and the effects that achieve it (#203).
  var preset = null;
  var statusText = { Converted: 'Converted', EscapeHatch: 'Uses Condition', Failed: "Doesn't convert yet" };
  var $ = function (id) { return document.getElementById(id); };

  function addOptions(select, values) {
    values.forEach(function (value) {
      var option = document.createElement('option');
      option.value = value.value;
      option.textContent = value.label;
      select.appendChild(option);
    });
  }

  function unique(list) {
    return list.filter(function (value, index) { return value && list.indexOf(value) === index; }).sort();
  }

  function goalsOf(entry) {
    return entry.g || [];
  }

  function matches(entry, filter) {
    if (filter.source && entry.s !== filter.source) { return false; }
    if (filter.kind && entry.k !== filter.kind) { return false; }
    if (filter.category && entry.c !== filter.category) { return false; }
    if (filter.goal && goalsOf(entry).indexOf(filter.goal) < 0) { return false; }
    if (filter.preset && !filter.preset.effects.some(function (e) { return entry.e.indexOf(e) >= 0; })) { return false; }
    if (filter.effect && entry.e.indexOf(filter.effect) < 0) { return false; }
    if (filter.status && entry.r !== filter.status) { return false; }
    // Only the sources whose policies have behaviour tests record them (x), and not for initiatives.
    if (filter.tests && entry.x !== filter.tests) { return false; }
    if (filter.hideDeprecated && entry.f.indexOf('deprecated') >= 0) { return false; }
    if (filter.words.length) {
      var text = (entry.t + ' ' + entry.d + ' ' + entry.c).toLowerCase();
      for (var i = 0; i < filter.words.length; i++) {
        if (text.indexOf(filter.words[i]) < 0) { return false; }
      }
    }
    return true;
  }

  function currentFilter() {
    return {
      words: $('q').value.toLowerCase().split(/\s+/).filter(Boolean),
      source: $('source').value,
      kind: $('kind').value,
      category: $('category').value,
      goal: $('goal').value,
      preset: preset,
      effect: $('effect').value,
      status: $('status').value,
      tests: $('tests').value,
      hideDeprecated: $('hide-deprecated').checked
    };
  }

  function sourceTitle(name) {
    for (var i = 0; i < data.sources.length; i++) {
      if (data.sources[i].name === name) { return data.sources[i].title; }
    }
    return name;
  }

  function find(list, id) {
    for (var i = 0; i < list.length; i++) {
      if (list[i].id === id) { return list[i]; }
    }
    return null;
  }

  function render() {
    var filter = currentFilter();
    var found = data.entries.filter(function (entry) { return matches(entry, filter); });
    var list = $('results');
    while (list.firstChild) { list.removeChild(list.firstChild); }
    found.slice(0, shown).forEach(function (entry) {
      var item = document.createElement('li');
      var link = document.createElement('a');
      link.href = entry.p;
      link.textContent = entry.t;
      item.appendChild(link);
      var status = document.createElement('span');
      status.className = 'badge status-' + entry.r.toLowerCase();
      status.textContent = statusText[entry.r] || entry.r;
      item.appendChild(document.createTextNode(' '));
      item.appendChild(status);
      if (entry.x === 'Passed') {
        var tested = document.createElement('span');
        tested.className = 'badge status-converted';
        tested.textContent = '\u2713 Tested';
        tested.title = 'Its behaviour tests pass';
        item.appendChild(document.createTextNode(' '));
        item.appendChild(tested);
      }
      var about = document.createElement('span');
      about.className = 'muted';
      about.textContent = ' ' + [entry.k, entry.e.join(', '), entry.c, sourceTitle(entry.s)].filter(Boolean).join(' · ');
      item.appendChild(about);
      if (entry.d) {
        var description = document.createElement('p');
        description.textContent = entry.d + (entry.d.length >= 240 ? '…' : '');
        item.appendChild(description);
      }
      list.appendChild(item);
    });
    $('count').textContent = found.length === 1 ? '1 definition' : found.length + ' definitions';
    $('more').hidden = found.length <= shown;
  }

  // The goal or preset chosen is kept in the address, so a link can share it.
  function remember() {
    var query = preset ? '?preset=' + encodeURIComponent(preset.id) : ($('goal').value ? '?goal=' + encodeURIComponent($('goal').value) : '');
    if (window.history && window.history.replaceState) {
      window.history.replaceState(null, '', window.location.pathname + query);
    }
  }

  function showPresets() {
    var buttons = $('presets').getElementsByTagName('button');
    for (var i = 0; i < buttons.length; i++) {
      buttons[i].setAttribute('aria-pressed', preset && buttons[i].getAttribute('data-preset') === preset.id ? 'true' : 'false');
    }
  }

  function choosePreset(chosen) {
    preset = chosen;
    $('goal').value = chosen ? chosen.goal : '';
    showPresets();
    remember();
    reset();
  }

  function reset() {
    shown = pageSize;
    render();
  }

  var request = new XMLHttpRequest();
  request.open('GET', 'index.json');
  request.onload = function () {
    if (request.status !== 200) {
      $('count').textContent = 'The index could not be loaded.';
      return;
    }
    data = JSON.parse(request.responseText);
    var goals = data.goals || [];
    var presets = data.presets || [];
    addOptions($('source'), data.sources.map(function (s) { return { value: s.name, label: s.title }; }));
    addOptions($('category'), unique(data.entries.map(function (e) { return e.c; })).map(function (c) { return { value: c, label: c }; }));
    addOptions($('goal'), goals.map(function (g) { return { value: g.id, label: g.label }; }));
    var effects = [];
    data.entries.forEach(function (e) { effects = effects.concat(e.e); });
    addOptions($('effect'), unique(effects).map(function (e) { return { value: e, label: e }; }));
    presets.forEach(function (p) {
      var button = document.createElement('button');
      button.type = 'button';
      button.textContent = p.label;
      button.setAttribute('data-preset', p.id);
      button.setAttribute('aria-pressed', 'false');
      button.title = (find(goals, p.goal) || { label: p.goal }).label + ', with ' + p.effects.join(', ');
      button.addEventListener('click', function () { choosePreset(preset && preset.id === p.id ? null : p); });
      $('presets').appendChild(button);
    });
    $('presets').hidden = presets.length === 0;
    $('tests').hidden = !data.entries.some(function (e) { return e.x; });
    ['q', 'source', 'kind', 'category', 'effect', 'status', 'tests', 'hide-deprecated'].forEach(function (id) {
      $(id).addEventListener(id === 'q' ? 'input' : 'change', reset);
    });
    // Choosing a goal by hand leaves the preset, whose effects would otherwise still apply.
    $('goal').addEventListener('change', function () {
      preset = null;
      showPresets();
      remember();
      reset();
    });
    $('filters').addEventListener('submit', function (event) { event.preventDefault(); });
    $('more').addEventListener('click', function () { shown += pageSize; render(); });
    var params = new URLSearchParams(window.location.search);
    // The coverage page links the policies whose behaviour tests pass, for a source, with the
    // deprecated ones shown, as it counts them.
    ['source', 'tests'].forEach(function (id) {
      var value = params.get(id);
      var options = $(id).options;
      for (var i = 0; i < options.length; i++) {
        if (value && options[i].value === value) { $(id).value = value; }
      }
    });
    if (params.get('deprecated') === 'show') { $('hide-deprecated').checked = false; }
    var linked = find(presets, params.get('preset'));
    if (linked) {
      preset = linked;
      $('goal').value = linked.goal;
      showPresets();
    }
    else if (find(goals, params.get('goal'))) {
      $('goal').value = params.get('goal');
    }
    render();
  };
  request.onerror = function () { $('count').textContent = 'The index could not be loaded.'; };
  request.send();
}());
