.pragma library

// What to call a monitor: the name you gave it, or where it sits around the main one.

function isMain(screen) {
    return screen.virtualX === 0 && screen.virtualY === 0
}

function area(screen) {
    const scale = screen.devicePixelRatio || 1
    return { x: screen.virtualX, y: screen.virtualY, width: screen.width * scale, height: screen.height * scale }
}

function place(screen, main) {
    if (isMain(screen))
        return "Main"
    const it = area(screen), home = area(main)
    const dx = (it.x + it.width / 2 - home.width / 2) / home.width
    const dy = (it.y + it.height / 2 - home.height / 2) / home.height
    if (Math.abs(dx) >= Math.abs(dy))
        return dx < 0 ? "Left" : "Right"
    return dy < 0 ? "Above" : "Below"
}

// The position alone, with the monitor's model added when two share it
function byPlace(screen, all) {
    const main = all.find(isMain) ?? screen
    const where = place(screen, main)
    return all.filter(other => place(other, main) === where).length > 1 ? where + " (" + screen.name + ")" : where
}

function label(screen, all, names) {
    return names?.[screen.name] || byPlace(screen, all)
}
