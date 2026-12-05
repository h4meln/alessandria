const instruments = {
  pen: `<defs><linearGradient id="pen-barrel"><stop stop-color="#172923"/><stop offset=".42" stop-color="#6a8274"/><stop offset=".64" stop-color="#3d574e"/><stop offset="1" stop-color="#192a23"/></linearGradient>
  <linearGradient id="pen-steel"><stop stop-color="#687573"/><stop offset=".48" stop-color="#f2f4ea"/><stop offset="1" stop-color="#737e77"/></linearGradient></defs>
  <path d="M17 17q0-7 7-7h2q7 0 7 7v79l-3 11H20l-3-11z" fill="url(#pen-barrel)" stroke="#182a23" stroke-width="1.3"/>
  <path d="M29 16h6q2 0 2 3v27q0 5-4 5V23h-4zM17 91h16v6H17z" fill="url(#pen-steel)" stroke="#606964"/>
  <path d="M20 105h10l-5 12z" fill="url(#pen-steel)" stroke="#53514b"/><path d="M25 116v3" stroke="#1e3026" stroke-width="1.4"/>
  <path d="M19 22v66" stroke="#aabcd0" opacity=".28"/>`,
  pencil: `<defs><linearGradient id="pencil-wood"><stop stop-color="#bd8751"/><stop offset=".49" stop-color="#ead7a7"/><stop offset="1" stop-color="#9a6c3b"/></linearGradient></defs>
  <path d="M16 17h18v79l-9 21-9-21z" fill="#e8a348" stroke="#644017" stroke-width="1.15"/>
  <path d="M18 18h6v79h-6z" fill="#ffcf74"/><path d="M28 19h5v78h-5z" fill="#b9762d"/>
  <path d="M16 95q5 4 9-1 5 6 9 1l-9 22z" fill="url(#pencil-wood)"/><path d="m22 109 3 10 3-10z" fill="#393637"/>
  <path d="M16 8q0-4 4-4h10q4 0 4 4v12H16z" fill="#c77878" stroke="#6e4344"/>
  <path d="M16 15h18v10H16z" fill="#c6b3a0" stroke="#84705c"/><path d="M17 18h16m-16 3h16" stroke="#784c3c" opacity=".46"/>`,
  marker: `<path d="M15 25q0-5 5-5h10q5 0 5 5v77q0 6-6 6h-8q-6 0-6-6z" fill="#e3ca61" stroke="#826e24"/>
  <path d="M16 34h18v57H16z" fill="#f2e289"/><path d="M19 36v53" stroke="#fff8c4" stroke-width="1.5"/>
  <path d="M20 20V12l10-8v16z" fill="#ad8b20" stroke="#796325"/><path d="M15 94h20v9q0 5-5 5H20q-5 0-5-5z" fill="#6b5530"/>`,
  eraser: `<defs><linearGradient id="rubber-tone" x2="1" y2="1"><stop stop-color="#f1aba1"/><stop offset="1" stop-color="#bf736e"/></linearGradient></defs>
  <path d="M12 29H37L42 35V96l-7 7H12L7 97V35z" fill="url(#rubber-tone)" stroke="#985951" stroke-width="1.3"/>
  <path d="M36 30 42 35V96l-7 7V36z" fill="#aa665e" opacity=".85"/>
  <path d="M10 50h26v35H10z" fill="#f0e6d8"/><path d="M10 51h26v8H10zM10 76h26v7H10z" fill="#618b85"/>
  <path d="M16 65h14m-12 4h10" stroke="#5d6259" stroke-width="1.4"/><path d="M12 33V46m0 44v7" stroke="#ffe4ce" opacity=".75"/>`,
};

export const instrument = (name, label) => `<button id="${name}-tool" class="instrument" type="button"
  aria-controls="ink-adjustments" aria-expanded="false" aria-keyshortcuts="ArrowUp" title="${label} · Hold for options" aria-label="${label}" data-tool="${name}">
  <svg width="48" height="120" viewBox="0 0 48 120" aria-hidden="true">${instruments[name]}</svg></button>`;
