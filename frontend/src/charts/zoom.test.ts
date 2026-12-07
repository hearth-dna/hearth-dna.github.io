import { describe, expect, it } from 'vitest'
import { fitWindow, isZoomed, panWindow, pointsInView, type TimeWindow, zoomWindow } from './zoom'

const DAY = 86_400_000
const full: TimeWindow = [0, 100 * DAY]

describe('zoomWindow', () => {
  it('halves the window around its middle', () => {
    expect(zoomWindow(full, full, 0.5)).toEqual([25 * DAY, 75 * DAY])
  })
  it('keeps the anchor where it is on screen', () => {
    // A quarter of the way across before and after.
    expect(zoomWindow([20 * DAY, 60 * DAY], full, 0.5, 30 * DAY)).toEqual([25 * DAY, 45 * DAY])
  })
  it('stays inside the full domain when zooming out near an edge', () => {
    expect(zoomWindow([0, 10 * DAY], full, 2, 10 * DAY)).toEqual([0, 20 * DAY])
    expect(zoomWindow([90 * DAY, 100 * DAY], full, 4)).toEqual([60 * DAY, 100 * DAY])
  })
  it('never shows more than the full domain or less than a day', () => {
    expect(zoomWindow([10 * DAY, 90 * DAY], full, 8)).toEqual(full)
    const [from, to] = zoomWindow([50 * DAY, 52 * DAY], full, 0.01)
    expect(to - from).toBe(DAY)
    expect(from).toBeGreaterThanOrEqual(50 * DAY)
    expect(to).toBeLessThanOrEqual(52 * DAY)
  })
  it('leaves a domain shorter than a day as it is', () => {
    expect(zoomWindow([0, DAY / 2], [0, DAY / 2], 0.5)).toEqual([0, DAY / 2])
  })
})

describe('panWindow', () => {
  it('moves the window and stops at the ends', () => {
    expect(panWindow([20 * DAY, 40 * DAY], full, 5 * DAY)).toEqual([25 * DAY, 45 * DAY])
    expect(panWindow([20 * DAY, 40 * DAY], full, -50 * DAY)).toEqual([0, 20 * DAY])
    expect(panWindow([20 * DAY, 40 * DAY], full, 500 * DAY)).toEqual([80 * DAY, 100 * DAY])
  })
})

describe('fitWindow', () => {
  it('brings a window left over from another domain back inside', () => {
    expect(fitWindow([-10 * DAY, 30 * DAY], full)).toEqual([0, 40 * DAY])
    expect(fitWindow([-50 * DAY, 500 * DAY], full)).toEqual(full)
  })
})

describe('isZoomed', () => {
  it('is false only for the full domain', () => {
    expect(isZoomed(full, full)).toBe(false)
    expect(isZoomed([0, 99 * DAY], full)).toBe(true)
    expect(isZoomed([DAY, 100 * DAY], full)).toBe(true)
  })
})

describe('pointsInView', () => {
  const points = [1, 5, 10, 20, 40].map((d) => ({ t: d * DAY }))
  const days = (view: TimeWindow) => pointsInView(points, view).map((p) => p.t / DAY)
  it('keeps the points inside and one neighbour on each side', () => {
    expect(days([8 * DAY, 25 * DAY])).toEqual([5, 10, 20, 40])
    expect(days([5 * DAY, 10 * DAY])).toEqual([1, 5, 10, 20])
  })
  it('keeps the two a line crosses the window between', () => {
    expect(days([11 * DAY, 19 * DAY])).toEqual([10, 20])
  })
  it('keeps the nearest one when the window is past either end', () => {
    expect(days([50 * DAY, 60 * DAY])).toEqual([40])
    expect(days([0, DAY / 2])).toEqual([1])
  })
  it('keeps everything in the full domain', () => {
    expect(days([0, 100 * DAY])).toEqual([1, 5, 10, 20, 40])
  })
})
