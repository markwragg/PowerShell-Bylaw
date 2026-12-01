// The conversion gallery's index (ADR-0050): search and filters over index.json. Everything shown
// comes from policy definitions, third-party text, so it is set with textContent, never as HTML.
(function () {
  'use strict';
  var pageSize = 100;
  var shown = pageSize;
  var data = null;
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

  function matches(entry, filter) {
    if (filter.source && entry.s !== filter.source) { return false; }
    if (filter.kind && entry.k !== filter.kind) { return false; }
    if (filter.category && entry.c !== filter.category) { return false; }
    if (filter.effect && entry.e.indexOf(filter.effect) < 0) { return false; }
    if (filter.status && entry.r !== filter.status) { return false; }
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
      effect: $('effect').value,
      status: $('status').value,
      hideDeprecated: $('hide-deprecated').checked
    };
  }

  function sourceTitle(name) {
    for (var i = 0; i < data.sources.length; i++) {
      if (data.sources[i].name === name) { return data.sources[i].title; }
    }
    return name;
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
    addOptions($('source'), data.sources.map(function (s) { return { value: s.name, label: s.title }; }));
    addOptions($('category'), unique(data.entries.map(function (e) { return e.c; })).map(function (c) { return { value: c, label: c }; }));
    var effects = [];
    data.entries.forEach(function (e) { effects = effects.concat(e.e); });
    addOptions($('effect'), unique(effects).map(function (e) { return { value: e, label: e }; }));
    ['q', 'source', 'kind', 'category', 'effect', 'status', 'hide-deprecated'].forEach(function (id) {
      $(id).addEventListener(id === 'q' ? 'input' : 'change', reset);
    });
    $('filters').addEventListener('submit', function (event) { event.preventDefault(); });
    $('more').addEventListener('click', function () { shown += pageSize; render(); });
    render();
  };
  request.onerror = function () { $('count').textContent = 'The index could not be loaded.'; };
  request.send();
}());
