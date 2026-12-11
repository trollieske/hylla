.pragma library

// Every glyph is drawn in a 24 by 24 box, the size the launcher's own icons
// use. A name maps to a path, and to the fill rule it needs: "evenodd" where
// the inside is a hole, which is how an outline icon is made from one path.
var paths = {
    folder: { path: "M10 4H4a2 2 0 0 0-2 2v12a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-8l-2-2z" },
    home: { path: "M10 20v-6h4v6h5v-8h3L12 3 2 12h3v8h5z" },
    clock: {
        path: "M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zm0 2a7 7 0 1 1 0 14 7 7 0 0 1 0-14z M11 7h2v6h5v2h-7V7z",
        rule: "evenodd",
    },
    images: {
        path: "M21 19V5a2 2 0 0 0-2-2H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2z M8.5 13.5l2.5 3.01L14.5 12l4.5 6H5l3.5-4.5z",
        rule: "evenodd",
    },
    videos: { path: "M18 4l2 4h-3l-2-4h-2l2 4h-3l-2-4H8l2 4H7L5 4H4a2 2 0 0 0-2 2v12a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2V4h-4z" },
    music: { path: "M12 3v10.55A4 4 0 1 0 14 17V7h4V3h-6z" },
    documents: {
        path: "M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8l-6-6zm2 16H8v-2h8v2zm0-4H8v-2h8v2zm-3-5V3.5L18.5 9H13z",
        rule: "evenodd",
    },
    archives: { path: "M4 3h16v5H4V3z M6 10h12v11H6V10z M11 5h2v1h-2z" },
    apps: { path: "M4 8h4V4H4v4zm6 12h4v-4h-4v4zm-6 0h4v-4H4v4zm0-6h4v-4H4v4zm6 0h4v-4h-4v4zm6-10v4h4V4h-4zm-6 4h4V4h-4v4zm6 6h4v-4h-4v4zm0 6h4v-4h-4v4z" },
    download: { path: "M19 9h-4V3H9v6H5l7 7 7-7zM5 18v2h14v-2H5z" },
    screenshot: {
        path: "M8 4L6.2 6H3a2 2 0 0 0-2 2v11a2 2 0 0 0 2 2h18a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-3.2L16 4H8zm4 5a5 5 0 1 1 0 10 5 5 0 0 1 0-10z",
        rule: "evenodd",
    },
    cleanup: { path: "M19 3l1.5 3.5L24 8l-3.5 1.5L19 13l-1.5-3.5L14 8l3.5-1.5L19 3z M6 9l1.2 2.8L10 13l-2.8 1.2L6 17l-1.2-2.8L2 13l2.8-1.2L6 9z" },
    duplicates: { path: "M16 1H4a2 2 0 0 0-2 2v14h2V3h12V1z M19 5H8a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h11a2 2 0 0 0 2-2V7a2 2 0 0 0-2-2zm-1 16H8V7h10v14z" },
    search: {
        path: "M15.5 14h-.79l-.28-.27A6.47 6.47 0 0 0 16 9.5 6.5 6.5 0 1 0 9.5 16c1.61 0 3.09-.59 4.23-1.57l.27.28v.79l5 4.99L20.49 19l-4.99-5zm-6 0A4.5 4.5 0 1 1 14 9.5 4.5 4.5 0 0 1 9.5 14z",
        rule: "evenodd",
    },
    grid: { path: "M3 3h8v8H3V3z M13 3h8v8h-8V3z M3 13h8v8H3v-8z M13 13h8v8h-8v-8z" },
    columns: { path: "M3 4h5v16H3V4z M9 4h5v16H9V4z M15 4h6v16h-6V4z" },
    list: { path: "M3 5h18v2H3V5z M3 11h18v2H3v-2z M3 17h18v2H3v-2z" },
    trash: { path: "M6 19a2 2 0 0 0 2 2h8a2 2 0 0 0 2-2V7H6v12z M19 4h-3.5l-1-1h-5l-1 1H5v2h14V4z" },
    play: { path: "M8 5v14l11-7L8 5z" },
    pause: { path: "M6 5h4v14H6V5z M14 5h4v14h-4V5z" },
    close: { path: "M19 6.4L17.6 5 12 10.6 6.4 5 5 6.4 10.6 12 5 17.6 6.4 19 12 13.4 17.6 19 19 17.6 13.4 12 19 6.4z" },
    back: { path: "M15.4 7.4L14 6l-6 6 6 6 1.4-1.4L10.8 12l4.6-4.6z" },
    forward: { path: "M8.6 16.6L10 18l6-6-6-6-1.4 1.4 4.6 4.6-4.6 4.6z" },
    down: { path: "M7 10l5 5 5-5H7z" },
    up: { path: "M4 12l1.4 1.4L11 7.8V20h2V7.8l5.6 5.6L20 12 12 4l-8 8z" },
    pin: { path: "M14 4v5l3 3v2h-4v6h-2v-6H7v-2l3-3V4h4z" },
    add: { path: "M11 5h2v6h6v2h-6v6h-2v-6H5v-2h6V5z" },
    check: { path: "M9 16.2L4.8 12l-1.4 1.4L9 19 21 7l-1.4-1.4L9 16.2z" },
    info: {
        path: "M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20zm1 15h-2v-6h2v6zm0-8h-2V7h2v2z",
        rule: "evenodd",
    },
    external: { path: "M19 19H5V5h7V3H3v18h18v-9h-2v7z M21 3h-8v2h4.6l-9.3 9.3 1.4 1.4L19 6.4V11h2V3z" },
    sort: { path: "M3 18h6v-2H3v2zM3 6v2h18V6H3zm0 7h12v-2H3v2z" },
    more: { path: "M6 10a2 2 0 1 0 0 4 2 2 0 0 0 0-4zm6 0a2 2 0 1 0 0 4 2 2 0 0 0 0-4zm6 0a2 2 0 1 0 0 4 2 2 0 0 0 0-4z" },
    copy: { path: "M16 1H4a2 2 0 0 0-2 2v14h2V3h12V1z M19 5H8a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h11a2 2 0 0 0 2-2V7a2 2 0 0 0-2-2z" },
    keyboard: { path: "M20 5H4a2 2 0 0 0-2 2v10a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2V7a2 2 0 0 0-2-2zM11 8h2v2h-2V8zm0 3h2v2h-2v-2zM8 8h2v2H8V8zm0 3h2v2H8v-2zM5 8h2v2H5V8zm0 3h2v2H5v-2zm2 3h10v2H7v-2zm10-3h2v2h-2v-2zm0-3h2v2h-2V8z" },
    disk: {
        path: "M4 4h16a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2zm1.5 3v7h13V7h-13zM6 15.5a1.5 1.5 0 1 0 0 3 1.5 1.5 0 0 0 0-3z",
        rule: "evenodd",
    },
    storage: { path: "M3 5h18v4H3V5z M3 10.5h18v4H3v-4z M3 16h18v4H3v-4z" },
    sparkle: {
        path: "M19 2l1.6 3.9L24 7.5l-3.4 1.6L19 13l-1.6-3.9L14 7.5l3.4-1.6L19 2z M7 9l1.3 3.2L11.5 13.5l-3.2 1.3L7 18l-1.3-3.2L2.5 13.5l3.2-1.3L7 9z M13 15l1 2.5L16.5 18.5 14 19.5 13 22l-1-2.5L9.5 18.5 12 17.5 13 15z",
    },
    check_circle: {
        path: "M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20zm-2 15l-5-5 1.4-1.4L10 14.2l7.6-7.6L19 8l-9 9z",
        rule: "evenodd",
    },
    eye: {
        path: "M12 4.5C7 4.5 2.73 7.61 1 12c1.73 4.39 6 7.5 11 7.5s9.27-3.11 11-7.5c-1.73-4.39-6-7.5-11-7.5zM12 17a5 5 0 1 1 0-10 5 5 0 0 1 0 10zm0-8a3 3 0 1 0 0 6 3 3 0 0 0 0-6z",
        rule: "evenodd",
    },
    terminal: {
        path: "M4 4h16a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2zm0 2v12h16V6H4zm2.5 2.5L11 12l-4.5 3.5-1.2-1.5L8.2 12 5.3 10l1.2-1.5zM12 14h6v2h-6v-2z",
        rule: "evenodd",
    },
    split: {
        path: "M4 4h16a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2zm0 2v12h7V6H4zm9 0v12h7V6h-7z",
        rule: "evenodd",
    },
    edit: {
        path: "M3 17.25V21h3.75L17.81 9.94l-3.75-3.75L3 17.25zM20.71 7.04a1 1 0 0 0 0-1.41l-2.34-2.34a1 1 0 0 0-1.41 0l-1.83 1.83 3.75 3.75 1.83-1.83z",
    },
    cloud: {
        path: "M19.35 10.04A7.49 7.49 0 0 0 12 4C9.11 4 6.6 5.64 5.35 8.04A5.994 5.994 0 0 0 0 14c0 3.31 2.69 6 6 6h13c2.76 0 5-2.24 5-5 0-2.64-2.05-4.78-4.65-4.96z",
    },
    network: {
        path: "M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm-1 17.93c-3.95-.49-7-3.85-7-7.93 0-.62.08-1.21.21-1.79L9 15v1c0 1.1.9 2 2 2v1.93zm6.9-2.54c-.26-.81-1-1.39-1.9-1.39h-1v-3c0-.55-.45-1-1-1H8v-2h2c.55 0 1-.45 1-1V7h2c1.1 0 2-.9 2-2v-.41c2.93 1.19 5 4.06 5 7.41 0 2.08-.8 3.97-2.1 5.39z",
    },
    server: {
        path: "M4 4h16a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2zm0 9h16a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2v-3a2 2 0 0 1 2-2zm2-6.5a1 1 0 1 0 0 2 1 1 0 0 0 0-2zm0 9a1 1 0 1 0 0 2 1 1 0 0 0 0-2z",
        rule: "evenodd",
    },
    eject: {
        path: "M5 17h14v2H5v-2zm7-12L5.33 15h13.34L12 5z",
    },
    settings: {
        path: "M19.14 12.94c.04-.31.06-.63.06-.94s-.02-.63-.06-.94l2.03-1.58a.49.49 0 0 0 .12-.61l-1.92-3.32a.49.49 0 0 0-.59-.22l-2.39.96a7.03 7.03 0 0 0-1.62-.94l-.36-2.54a.48.48 0 0 0-.48-.41h-3.84a.48.48 0 0 0-.48.41l-.36 2.54c-.59.24-1.13.57-1.62.94l-2.39-.96a.49.49 0 0 0-.59.22L2.74 8.87a.48.48 0 0 0 .12.61l2.03 1.58c-.04.31-.06.63-.06.94s.02.63.06.94l-2.03 1.58a.49.49 0 0 0-.12.61l1.92 3.32c.12.22.37.29.59.22l2.39-.96c.5.38 1.03.7 1.62.94l.36 2.54c.05.24.24.41.48.41h3.84c.24 0 .44-.17.48-.41l.36-2.54c.59-.24 1.13-.56 1.62-.94l2.39.96c.22.08.47 0 .59-.22l1.92-3.32a.49.49 0 0 0-.12-.61l-2.01-1.58zM12 15.6A3.6 3.6 0 1 1 12 8.4a3.6 3.6 0 0 1 0 7.2z",
        rule: "evenodd",
    },
};
