#!/usr/bin/env node
// Draw the shop's menu tiles.
//
// The pictures a counter screen shows are the shop's own. Ours are drawn here
// rather than photographed: a sample that ships borrowed marketing photos
// teaches the wrong thing, and a shop that has not photographed its menu is the
// normal case anyway — these are what a shop gets from its own colours.
//
// Rendered at 648x256 because the tile is 324x128 logical at 2x. Anything
// larger is paid for on first load and thrown away on every frame after:
// measured, a 512x512 original cost 1,268ms on first entry against 57ms for the
// sized tile, and from the third entry the two are identical.
//
//   node _render.mjs          # report
//   node _render.mjs --write  # draw the JPEGs
//
// Drawing needs playwright. The tiles it produces are committed beside this
// file, so nothing in the sample's build or test path depends on it.

import { writeFileSync } from 'node:fs'
import { dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

const HERE = dirname(fileURLToPath(import.meta.url))

const W = 648
const H = 256

/// One shared stage, so seven tiles read as one set.
///
/// Rules, all learned by laying the seven side by side rather than looking at
/// them one at a time:
///
///   GROUND   every subject sits on the same line
///   HEIGHT   every subject occupies the same vertical band, so a glass is not
///            half the weight of a cup on the same menu
///   CX       the centre is the centre of the whole silhouette — a cup with a
///            handle has to be shifted left by half the handle, or the set
///            visibly wanders
///   LIGHT    one light, upper left. Every highlight is on the same side and
///            every contact shadow falls the same way. Mixed light is the one
///            thing that reads as "clip art" no matter how well each piece is
///            drawn.
const CX = 324
const GROUND = 200
const TOP = 62 // subject band: 138px tall, the same for every item

/// The ground the subject stands on: a tight contact shadow that anchors it,
/// under a wider soft one that gives the tile depth. Two shadows rather than
/// one is most of the difference between "sitting" and "floating".
const stand = (rx) => `
  <ellipse cx="${CX}" cy="${GROUND + 10}" rx="${rx * 1.35}" ry="${rx * 0.2}" fill="url(#soft)"/>
  <ellipse cx="${CX}" cy="${GROUND + 5}" rx="${rx}" ry="${rx * 0.13}" fill="#00000024"/>`

/// Steam. Three strands, none of them the same length, because symmetry reads
/// as a decoration rather than as heat.
const steam = (y) => `
  <g fill="none" stroke="#ffffff" stroke-linecap="round" opacity="0.42">
    <path d="M${CX - 26} ${y}q11-15 0-30t0-26" stroke-width="5"/>
    <path d="M${CX} ${y - 6}q12-17 0-34t0-24" stroke-width="6" opacity="0.8"/>
    <path d="M${CX + 26} ${y}q11-14 0-28t0-20" stroke-width="5"/>
  </g>`

/// The white cup, drawn once. Two items are served in it, and drawing it twice
/// is how the pair stops matching.
const cup = ({ surface, surfaceLight, art = '' }) => `
  <g transform="translate(-13 0)">
    ${/* saucer */ ''}
    <ellipse cx="${CX - 5}" cy="${GROUND - 2}" rx="106" ry="19" fill="url(#china)"/>
    <ellipse cx="${CX - 5}" cy="${GROUND - 6}" rx="106" ry="19" fill="#ffffff"/>
    <ellipse cx="${CX - 5}" cy="${GROUND - 6}" rx="78" ry="13" fill="#00000010"/>
    ${/* handle behind the body */ ''}
    <path d="M${CX + 74} ${TOP + 46}h16a28 28 0 0 1 0 56h-16"
          fill="none" stroke="#e9e2d9" stroke-width="13"/>
    <path d="M${CX + 74} ${TOP + 44}h16a28 28 0 0 1 0 56h-16"
          fill="none" stroke="url(#china)" stroke-width="11"/>
    ${/* body */ ''}
    <path d="M${CX - 84} ${TOP + 30}h158v54a54 54 0 0 1-54 54h-50a54 54 0 0 1-54-54z"
          fill="url(#china)"/>
    ${/* the shaded side. A gradient over the same silhouette, not a second
         shape laid on top: a flat overlay leaves a straight seam down the
         middle of a round cup, which is exactly what it looked like. */ ''}
    <path d="M${CX - 84} ${TOP + 30}h158v54a54 54 0 0 1-54 54h-50a54 54 0 0 1-54-54z"
          fill="url(#cupshade)"/>
    ${/* liquid */ ''}
    <ellipse cx="${CX - 5}" cy="${TOP + 31}" rx="79" ry="15" fill="${surface}"/>
    <ellipse cx="${CX - 5}" cy="${TOP + 29}" rx="79" ry="15" fill="url(#drink)"/>
    <ellipse cx="${CX - 5}" cy="${TOP + 27}" rx="58" ry="10" fill="${surfaceLight}" opacity="0.55"/>
    ${art}
    ${/* rim highlight — the cup's own edge catching the light */ ''}
    <path d="M${CX - 84} ${TOP + 33}a84 15 0 0 1 60-14" fill="none"
          stroke="#ffffff" stroke-width="4" opacity="0.85" stroke-linecap="round"/>
  </g>`

/// A tumbler, drawn once, for the three cold drinks.
const glass = ({ liquid, top, fill = 0.62, extra = '' }) => {
  // Wider and taller than the first cut of these tiles. Laid beside the cups,
  // a 116-wide glass read as a smaller order rather than as a different vessel,
  // and weight parity across the set is the rule that keeps a menu even.
  const rimY = TOP - 14
  const baseY = GROUND - 4
  const surfaceY = rimY + (baseY - rimY) * (1 - fill)
  // The taper: 4px narrower on each side per 100px of height.
  const halfAt = (y) => 66 - ((y - rimY) / (baseY - rimY)) * 13
  const hs = halfAt(surfaceY)
  return `
  ${/* body, back wall */ ''}
  <path d="M${CX - 66} ${rimY}h132l-13 ${baseY - rimY}a15 15 0 0 1-15 12h-74a15 15 0 0 1-15-12z"
        fill="url(#glassbody)"/>
  ${/* liquid */ ''}
  <path d="M${CX - hs} ${surfaceY}h${hs * 2}l-13 ${baseY - surfaceY}a14 14 0 0 1-14 10h-66a14 14 0 0 1-14-10z"
        fill="${liquid}"/>
  <ellipse cx="${CX}" cy="${surfaceY}" rx="${hs}" ry="9" fill="${top}"/>
  ${extra}
  ${/* front wall: the glass in front of what it holds */ ''}
  <path d="M${CX - 66} ${rimY}h132l-13 ${baseY - rimY}a15 15 0 0 1-15 12h-74a15 15 0 0 1-15-12z"
        fill="url(#glassface)"/>
  ${/* two verticals of specular, the left one brighter */ ''}
  <path d="M${CX - 52} ${rimY + 14}l-7 ${baseY - rimY - 40}" stroke="#ffffff" stroke-width="7"
        opacity="0.55" fill="none" stroke-linecap="round"/>
  <path d="M${CX + 51} ${rimY + 26}l-6 ${baseY - rimY - 66}" stroke="#ffffff" stroke-width="4"
        opacity="0.3" fill="none" stroke-linecap="round"/>
  ${/* rim */ ''}
  <ellipse cx="${CX}" cy="${rimY}" rx="66" ry="11" fill="none" stroke="#ffffff"
           stroke-width="4" opacity="0.75"/>`
}

const items = [
  {
    id: 'flat-white',
    bg: ['#f7ebdd', '#e8cdb6'],
    defs: `
      <radialGradient id="drink" cx="0.36" cy="0.3" r="0.85">
        <stop offset="0" stop-color="#e2b98f"/>
        <stop offset="1" stop-color="#c08553"/>
      </radialGradient>`,
    art: `
      ${stand(88)}
      ${cup({
        surface: '#c9926a',
        surfaceLight: '#f0d3b4',
        // A rosetta, drawn as leaves rather than as a symmetric flower: the
        // pour is one motion, so the leaves get smaller toward the handle.
        art: `
        <g fill="#fffdf7" opacity="0.94">
          ${/* leaves widen away from the pour and the whole thing is squashed
               vertically, because it is being seen at the angle the crema is */ ''}
          <ellipse cx="${CX - 5}" cy="${TOP + 20}" rx="11" ry="4"/>
          <ellipse cx="${CX - 5}" cy="${TOP + 26}" rx="20" ry="5"/>
          <ellipse cx="${CX - 5}" cy="${TOP + 32}" rx="27" ry="5.5"/>
          <ellipse cx="${CX - 5}" cy="${TOP + 38}" rx="21" ry="4.5"/>
          <ellipse cx="${CX - 5}" cy="${TOP + 43}" rx="12" ry="3.5"/>
          <path d="M${CX - 5} ${TOP + 16}v31" stroke="#fffdf7" stroke-width="3.5"
                stroke-linecap="round"/>
        </g>`,
      })}
      ${steam(TOP + 6)}`,
  },
  {
    id: 'cold-brew',
    bg: ['#eedcd7', '#d8b3ae'],
    defs: `
      <linearGradient id="brew" x1="0" y1="0" x2="0.2" y2="1">
        <stop offset="0" stop-color="#5c3722"/>
        <stop offset="1" stop-color="#331c11"/>
      </linearGradient>`,
    art: `
      ${stand(72)}
      ${glass({
        liquid: 'url(#brew)',
        top: '#6b442c',
        fill: 0.74,
        // Ice: three cubes, each turned differently, each with one lit face.
        // Cubes all at the same angle is the tell of a drawn drink.
        extra: `
        <g>
          <g transform="rotate(-12 ${CX - 20} ${TOP + 44})">
            <rect x="${CX - 42}" y="${TOP + 26}" width="42" height="36" rx="9" fill="#ffffff" opacity="0.34"/>
            <path d="M${CX - 42} ${TOP + 33}h42" stroke="#ffffff" stroke-width="7" opacity="0.28"/>
            <path d="M${CX - 36} ${TOP + 34}h13" stroke="#ffffff" stroke-width="5"
                  opacity="0.75" stroke-linecap="round"/>
          </g>
          <g transform="rotate(14 ${CX + 16} ${TOP + 76})">
            <rect x="${CX - 2}" y="${TOP + 58}" width="38" height="34" rx="8" fill="#ffffff" opacity="0.28"/>
            <path d="M${CX - 2} ${TOP + 64}h38" stroke="#ffffff" stroke-width="6" opacity="0.22"/>
            <path d="M${CX + 4} ${TOP + 66}h12" stroke="#ffffff" stroke-width="5"
                  opacity="0.6" stroke-linecap="round"/>
          </g>
          <g transform="rotate(-6 ${CX - 12} ${TOP + 104})">
            <rect x="${CX - 32}" y="${TOP + 88}" width="40" height="32" rx="8" fill="#ffffff" opacity="0.2"/>
            <path d="M${CX - 26} ${TOP + 95}h11" stroke="#ffffff" stroke-width="4"
                  opacity="0.45" stroke-linecap="round"/>
          </g>
        </g>`,
      })}
      ${/* The straw, in front of everything, and long enough to reach the ice.
           A straw that stops at the rim reads as a thermometer. */ ''}
      <g transform="rotate(11 ${CX + 30} ${TOP + 40})">
        <rect x="${CX + 26}" y="${TOP - 34}" width="10" height="${GROUND - TOP + 14}" rx="5" fill="#f6f1ea"/>
        <rect x="${CX + 26}" y="${TOP - 34}" width="3.5" height="${GROUND - TOP + 14}" rx="1.75"
              fill="#ffffff" opacity="0.75"/>
        ${/* stripes only up where the drinker holds it */ ''}
        <rect x="${CX + 26}" y="${TOP - 26}" width="10" height="11" fill="#d8746a"/>
        <rect x="${CX + 26}" y="${TOP - 6}" width="10" height="11" fill="#d8746a"/>
        ${/* below the surface it is seen through coffee */ ''}
        <rect x="${CX + 26}" y="${TOP + 34}" width="10" height="${GROUND - TOP - 54}"
              fill="#3a2317" opacity="0.45"/>
      </g>
      ${/* condensation */ ''}
      <g fill="#ffffff" opacity="0.35">
        <circle cx="${CX - 30}" cy="${TOP + 118}" r="3.5"/>
        <circle cx="${CX + 22}" cy="${TOP + 40}" r="3"/>
        <circle cx="${CX + 33}" cy="${TOP + 100}" r="2.5"/>
        <circle cx="${CX - 44}" cy="${TOP + 70}" r="2.5"/>
      </g>`,
  },
  {
    id: 'sparkling',
    bg: ['#e6eef6', '#c8d3e0'],
    defs: `
      <linearGradient id="water" x1="0" y1="0" x2="0.3" y2="1">
        <stop offset="0" stop-color="#eef6ff"/>
        <stop offset="1" stop-color="#cfe0f0"/>
      </linearGradient>`,
    art: `
      ${stand(70)}
      ${glass({
        liquid: 'url(#water)',
        top: '#f2f9ff',
        fill: 0.7,
        // Bubbles rise in threads, not in a field: each thread starts at a
        // point on the base and thins as it climbs.
        extra: `
        <g fill="#ffffff">
          <circle cx="${CX - 22}" cy="${TOP + 116}" r="5" opacity="0.9"/>
          <circle cx="${CX - 19}" cy="${TOP + 96}" r="4" opacity="0.8"/>
          <circle cx="${CX - 23}" cy="${TOP + 78}" r="3" opacity="0.7"/>
          <circle cx="${CX - 20}" cy="${TOP + 62}" r="2.2" opacity="0.6"/>
          <circle cx="${CX + 14}" cy="${TOP + 104}" r="4.5" opacity="0.85"/>
          <circle cx="${CX + 17}" cy="${TOP + 86}" r="3.2" opacity="0.7"/>
          <circle cx="${CX + 13}" cy="${TOP + 70}" r="2.4" opacity="0.6"/>
          <circle cx="${CX - 2}" cy="${TOP + 122}" r="3.4" opacity="0.75"/>
          <circle cx="${CX + 1}" cy="${TOP + 104}" r="2.4" opacity="0.6"/>
        </g>`,
      })}
      ${/* lemon wedge on the rim: rind, flesh, segments */ ''}
      <g transform="translate(${CX + 44} ${TOP - 12}) rotate(18)">
        <path d="M0 0a34 34 0 0 1 34 34H0z" fill="#f4d979"/>
        <path d="M0 4a30 30 0 0 1 30 30H0z" fill="#fbeeae"/>
        <g stroke="#e9c65f" stroke-width="2" opacity="0.9">
          <path d="M2 8l22 22M2 16l16 16M2 24l8 8M10 6l20 20"/>
        </g>
        <path d="M0 0a34 34 0 0 1 34 34" fill="none" stroke="#e2bf52" stroke-width="4"/>
      </g>`,
  },
  {
    id: 'matcha-latte',
    bg: ['#e9f0dd', '#cbd6b4'],
    defs: `
      ${/* The layers are level, because the drink is: an angled gradient made
           the milk line run downhill across the glass. */ ''}
      <linearGradient id="matcha" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0" stop-color="#9dbd6f"/>
        <stop offset="0.40" stop-color="#7fa254"/>
        <stop offset="0.52" stop-color="#e9edd8"/>
        <stop offset="0.62" stop-color="#fdf9ef"/>
        <stop offset="1" stop-color="#f3ead6"/>
      </linearGradient>`,
    art: `
      ${stand(70)}
      ${glass({
        // The layered pour is the thing people order it for, so the glass is
        // the honest vessel: in a cup you would not see it.
        liquid: 'url(#matcha)',
        top: '#a9c882',
        fill: 0.76,
        extra: `
        <g fill="#3f5c25" opacity="0.35">
          <circle cx="${CX - 14}" cy="${TOP + 30}" r="2"/>
          <circle cx="${CX + 6}" cy="${TOP + 26}" r="1.6"/>
          <circle cx="${CX + 18}" cy="${TOP + 33}" r="1.8"/>
          <circle cx="${CX - 2}" cy="${TOP + 36}" r="1.4"/>
        </g>`,
      })}`,
  },
  {
    id: 'hojicha',
    bg: ['#f3e5d2', '#dcc4a8'],
    defs: `
      <radialGradient id="drink" cx="0.36" cy="0.3" r="0.85">
        <stop offset="0" stop-color="#b8834f"/>
        <stop offset="1" stop-color="#7c4d27"/>
      </radialGradient>`,
    art: `
      ${stand(84)}
      ${/* a handleless cup: hojicha is served in one, and it also keeps the
           two hot drinks from being the same silhouette */ ''}
      <ellipse cx="${CX}" cy="${GROUND - 2}" rx="108" ry="19" fill="url(#china)"/>
      <ellipse cx="${CX}" cy="${GROUND - 6}" rx="108" ry="19" fill="#ffffff"/>
      <ellipse cx="${CX}" cy="${GROUND - 6}" rx="78" ry="13" fill="#00000010"/>
      <path d="M${CX - 76} ${TOP + 46}h152l-20 ${GROUND - TOP - 76}a30 30 0 0 1-30 22h-52a30 30 0 0 1-30-22z"
            fill="url(#china)"/>
      <path d="M${CX - 76} ${TOP + 46}h152l-20 ${GROUND - TOP - 76}a30 30 0 0 1-30 22h-52a30 30 0 0 1-30-22z"
            fill="url(#cupshade)"/>
      <ellipse cx="${CX}" cy="${TOP + 47}" rx="76" ry="16" fill="#8a5a33"/>
      <ellipse cx="${CX}" cy="${TOP + 45}" rx="76" ry="16" fill="url(#drink)"/>
      <ellipse cx="${CX}" cy="${TOP + 43}" rx="54" ry="10" fill="#c69256" opacity="0.5"/>
      ${/* the cup's own rim, drawn over the tea: without it the liquid sits on
           top of the cup as a dark band rather than inside it */ ''}
      <ellipse cx="${CX}" cy="${TOP + 46}" rx="76" ry="16" fill="none"
               stroke="url(#china)" stroke-width="7"/>
      <path d="M${CX - 76} ${TOP + 49}a76 16 0 0 1 56-15" fill="none" stroke="#ffffff"
            stroke-width="4" opacity="0.85" stroke-linecap="round"/>
      ${steam(TOP + 20)}`,
  },
  {
    id: 'sourdough',
    bg: ['#f5e9d2', '#e2cdaa'],
    defs: `
      <radialGradient id="crust" cx="0.35" cy="0.2" r="0.9">
        <stop offset="0" stop-color="#e0ac68"/>
        <stop offset="0.65" stop-color="#c98d4c"/>
        <stop offset="1" stop-color="#a06c33"/>
      </radialGradient>
      <linearGradient id="crumb" x1="0" y1="0" x2="0.3" y2="1">
        <stop offset="0" stop-color="#f4e6c9"/>
        <stop offset="1" stop-color="#dfc79c"/>
      </linearGradient>`,
    art: `
      ${stand(104)}
      ${/* The boule fills the band. A loaf drawn low and small reads as a bun,
           and next to a full-height cup it also breaks the set's weight. */ ''}
      <g transform="translate(-26 0)">
        <path d="M${CX - 104} ${GROUND - 2}q0-116 104-116t104 116a13 13 0 0 1-13 12H${CX - 91}a13 13 0 0 1-13-12z"
              fill="url(#crust)"/>
        ${/* The ear: the lip the scoring opened along, lit on its upper edge.
             It follows the dome rather than sitting on it as a patch. */ ''}
        <path d="M${CX - 66} ${GROUND - 62}q30-52 88-42-8 5-15 17-28-6-58 32z"
              fill="#e9bf80" opacity="0.85"/>
        <path d="M${CX - 66} ${GROUND - 62}q30-52 88-42" fill="none" stroke="#9a6530"
              stroke-width="6" stroke-linecap="round" opacity="0.5"/>
        <path d="M${CX - 62} ${GROUND - 58}q29-47 82-38" fill="none" stroke="#fff3dd"
              stroke-width="3.5" stroke-linecap="round" opacity="0.55"/>
        ${/* one shorter score beside the main one — a second curve low on the
             dome starts reading as a face */ ''}
        <path d="M${CX + 10} ${GROUND - 84}q18-4 32 6"
              fill="none" stroke="#9a6530" stroke-width="5" stroke-linecap="round" opacity="0.28"/>
        ${/* flour dust */ ''}
        <g fill="#fdf6e6" opacity="0.5">
          <circle cx="${CX - 52}" cy="${GROUND - 74}" r="2.6"/>
          <circle cx="${CX + 18}" cy="${GROUND - 92}" r="2.2"/>
          <circle cx="${CX + 58}" cy="${GROUND - 48}" r="2.4"/>
          <circle cx="${CX - 14}" cy="${GROUND - 34}" r="2"/>
          <circle cx="${CX + 34}" cy="${GROUND - 70}" r="1.8"/>
        </g>
      </g>
      ${/* One slice, leaning against the loaf, cut side out: the crumb is what
           a bakery is actually selling. */ ''}
      <g transform="translate(92 0) rotate(-11 ${CX + 30} ${GROUND})">
        <path d="M${CX - 18} ${GROUND - 4}q-6-116 56-116t56 116a11 11 0 0 1-11 10h-90a11 11 0 0 1-11-10z"
              fill="url(#crumb)"/>
        <path d="M${CX - 18} ${GROUND - 4}q-6-116 56-116t56 116" fill="none"
              stroke="url(#crust)" stroke-width="12"/>
        <g fill="#d9c299" opacity="0.8">
          <ellipse cx="${CX + 20}" cy="${GROUND - 50}" rx="8" ry="6" transform="rotate(-18 ${CX + 20} ${GROUND - 50})"/>
          <ellipse cx="${CX + 48}" cy="${GROUND - 68}" rx="6" ry="4.5" transform="rotate(12 ${CX + 48} ${GROUND - 68})"/>
          <ellipse cx="${CX + 62}" cy="${GROUND - 38}" rx="7" ry="5" transform="rotate(-8 ${CX + 62} ${GROUND - 38})"/>
          <ellipse cx="${CX + 34}" cy="${GROUND - 26}" rx="5" ry="4"/>
          <ellipse cx="${CX + 70}" cy="${GROUND - 62}" rx="4" ry="3.2"/>
          <ellipse cx="${CX + 44}" cy="${GROUND - 44}" rx="4.5" ry="3.4"/>
        </g>
      </g>`,
  },
  {
    // Two halves leaning, cut side out — that is what tells a sandwich from a
    // wedge of anything else.
    id: 'egg-sandwich',
    bg: ['#eeeadf', '#cfcabd'],
    defs: `
      <linearGradient id="bread" x1="0" y1="0" x2="0.2" y2="1">
        <stop offset="0" stop-color="#e6b774"/>
        <stop offset="1" stop-color="#c9954d"/>
      </linearGradient>
      <linearGradient id="wedgeshade" x1="0" y1="0" x2="1" y2="0">
        <stop offset="0" stop-color="#ffffff" stop-opacity="0.22"/>
        <stop offset="0.45" stop-color="#000000" stop-opacity="0"/>
        <stop offset="1" stop-color="#000000" stop-opacity="0.14"/>
      </linearGradient>
      <linearGradient id="egg" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0" stop-color="#f9dd8d"/>
        <stop offset="1" stop-color="#eec45f"/>
      </linearGradient>`,
    art: `
      ${stand(100)}
      ${/* Two halves, cut side out, the near one bigger and standing taller.
           Drawn as a stack — bottom slice, filling, top slice — rather than as
           a triangle with things painted inside it, because the layers are the
           whole reason a sandwich is photographed at all. */ ''}
      ${[
        { dx: -50, rot: -7, s: 1 },
        { dx: 50, rot: 6, s: 0.9 },
      ].map(({ dx, rot, s }) => {
        // The wedge as a triangle, and every layer as a slice across it. Its
        // width at any height is what makes the layers taper with the bread
        // instead of running past it.
        const halfW = 86 * s
        const tall = (GROUND - TOP - 10) * s
        const apexY = GROUND - tall
        const halfAt = (y) => halfW * ((GROUND - y) / tall)
        const y1 = GROUND - tall * 0.34 // where the filling shows
        const w1 = halfAt(y1)
        return `
      <g transform="translate(${dx} 0) rotate(${rot} ${CX} ${GROUND})"
         stroke-linejoin="round">
        ${/* The wedge: crust outline, soft crumb face inside it. Standing on
             the cut edge is how a half sandwich is put on a plate, and the
             filling shows along that edge. */ ''}
        <path d="M${CX - halfW} ${GROUND}H${CX + halfW}L${CX} ${apexY}z"
              fill="url(#bread)" stroke="url(#bread)" stroke-width="${14 * s}"/>
        <path d="M${CX - halfW + 16 * s} ${GROUND - 8 * s}H${CX + halfW - 16 * s}L${CX} ${apexY + 26 * s}z"
              fill="#fdf7ea"/>
        ${/* the filling, along the edge it was cut on */ ''}
        <path d="M${CX - w1} ${y1}H${CX + w1}L${CX + halfW - 18 * s} ${GROUND - 10 * s}H${CX - halfW + 18 * s}z"
              fill="url(#egg)"/>
        <g fill="#fffdf4">
          <circle cx="${CX - 18 * s}" cy="${y1 + 12 * s}" r="${6 * s}"/>
          <circle cx="${CX + 22 * s}" cy="${y1 + 15 * s}" r="${4.5 * s}"/>
          <circle cx="${CX - 46 * s}" cy="${y1 + 17 * s}" r="${3.5 * s}"/>
        </g>
        <circle cx="${CX - 18 * s}" cy="${y1 + 12 * s}" r="${2.6 * s}" fill="#e8a933"/>
        ${/* lettuce escaping along the same edge */ ''}
        <path d="M${CX - w1 + 2} ${y1 + 1}q${17 * s} -${8 * s} ${33 * s} 1t${31 * s} -1"
              fill="none" stroke="#8fb86c" stroke-width="${7 * s}" stroke-linecap="round"/>
        <path d="M${CX - w1 + 2} ${y1 - 1}q${17 * s} -${8 * s} ${33 * s} 1t${31 * s} -1"
              fill="none" stroke="#b9d79a" stroke-width="${2.5 * s}" stroke-linecap="round"/>
        ${/* the lit edge, upper left, same light as everything else */ ''}
        <path d="M${CX - halfW + 4} ${GROUND - 4}L${CX} ${apexY}" fill="none" stroke="#f2d29b"
              stroke-width="${4 * s}" stroke-linecap="round" opacity="0.9"/>
        ${/* and the shaded right face */ ''}
        <path d="M${CX - halfW} ${GROUND}H${CX + halfW}L${CX} ${apexY}z" fill="url(#wedgeshade)"/>
      </g>`
      }).join('')}`,
  },
]

const svg = (it) => `
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${W} ${H}" width="${W}" height="${H}">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="0.55" y2="1">
      <stop offset="0" stop-color="${it.bg[0]}"/>
      <stop offset="1" stop-color="${it.bg[1]}"/>
    </linearGradient>
    ${/* the light itself: a soft glow behind the subject, upper left */ ''}
    <radialGradient id="glow" cx="0.36" cy="0.28" r="0.75">
      <stop offset="0" stop-color="#ffffff" stop-opacity="0.5"/>
      <stop offset="1" stop-color="#ffffff" stop-opacity="0"/>
    </radialGradient>
    <radialGradient id="soft" cx="0.5" cy="0.5" r="0.5">
      <stop offset="0" stop-color="#000000" stop-opacity="0.16"/>
      <stop offset="1" stop-color="#000000" stop-opacity="0"/>
    </radialGradient>
    ${/* white ceramic is never flat white */ ''}
    <linearGradient id="china" x1="0" y1="0" x2="0.35" y2="1">
      <stop offset="0" stop-color="#ffffff"/>
      <stop offset="1" stop-color="#ece6dd"/>
    </linearGradient>
    <linearGradient id="cupshade" x1="0" y1="0" x2="1" y2="0">
      <stop offset="0" stop-color="#ffffff" stop-opacity="0.35"/>
      <stop offset="0.42" stop-color="#000000" stop-opacity="0"/>
      <stop offset="1" stop-color="#000000" stop-opacity="0.16"/>
    </linearGradient>
    <linearGradient id="glassbody" x1="0" y1="0" x2="0.3" y2="1">
      <stop offset="0" stop-color="#ffffff" stop-opacity="0.42"/>
      <stop offset="1" stop-color="#ffffff" stop-opacity="0.16"/>
    </linearGradient>
    <linearGradient id="glassface" x1="0" y1="0" x2="1" y2="0">
      <stop offset="0" stop-color="#ffffff" stop-opacity="0.22"/>
      <stop offset="0.5" stop-color="#ffffff" stop-opacity="0.04"/>
      <stop offset="1" stop-color="#ffffff" stop-opacity="0.18"/>
    </linearGradient>
    ${it.defs ?? ''}
  </defs>
  <rect width="${W}" height="${H}" fill="url(#bg)"/>
  <rect width="${W}" height="${H}" fill="url(#glow)"/>
  ${/* the surface the subject stands on: a shade darker below the ground line */ ''}
  <rect y="${GROUND + 6}" width="${W}" height="${H - GROUND - 6}" fill="#00000008"/>
  ${it.art}
</svg>`

const write = process.argv.includes('--write')
if (!write) {
  for (const it of items) console.log(`  would draw ${it.id}.jpg`)
  console.log(`\n${items.length} tiles — pass --write to draw`)
  process.exit(0)
}

// Playwright is resolved from here, or from wherever PLAYWRIGHT_PATH points.
// The sample carries no absolute paths — a drawing tool that only its author
// can run would put one in the tree, and the tiles it draws are committed, so
// nothing in the build or test path needs it at all.
let chromium
for (const spec of ['playwright', process.env.PLAYWRIGHT_PATH].filter(Boolean)) {
  try {
    ;({ chromium } = await import(spec))
    break
  } catch {
    // try the next one
  }
}
if (!chromium) {
  console.error(
    'playwright not found. The tiles are committed beside this file, so nothing\n' +
      'needs it unless you are redrawing them:\n' +
      '  npm i playwright && npx playwright install chromium\n' +
      'or point at an existing install:\n' +
      '  PLAYWRIGHT_PATH=/path/to/node_modules/playwright/index.mjs node _render.mjs --write',
  )
  process.exit(1)
}

const browser = await chromium.launch()
const page = await browser.newPage({
  viewport: { width: W, height: H },
  deviceScaleFactor: 1,
})
for (const it of items) {
  const data = `data:image/svg+xml;base64,${Buffer.from(svg(it)).toString('base64')}`
  await page.setContent(
    `<style>html,body{margin:0;padding:0}img{display:block;width:${W}px;height:${H}px}</style>` +
      `<img src="${data}">`,
  )
  await page.waitForFunction(() => {
    const i = document.querySelector('img')
    return i && i.complete && i.naturalWidth > 0
  })
  // 88 rather than 82: these have gradients now, and banding on a menu tile is
  // more expensive to look at than the two kilobytes it saves.
  const buf = await page.screenshot({ type: 'jpeg', quality: 88 })
  writeFileSync(`${HERE}/${it.id}.jpg`, buf)
  console.log(`  ${it.id}.jpg  ${(buf.length / 1024).toFixed(0)} KB`)
}
await browser.close()
console.log(`\ndrew ${items.length} tiles at ${W}x${H}`)
