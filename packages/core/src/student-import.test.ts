import { describe, expect, it } from 'vitest'
import {
  INVALID_DATE,
  chunkRows,
  excelSerialToIso,
  mapImportHeaders,
  tableToImportRows,
  toBirthDate,
  toText,
} from './student-import'

describe('toText (Atomic CRM)', () => {
  it('обрезает и пустое — undefined', () => {
    expect(toText('  Айбек ')).toBe('Айбек')
    expect(toText('   ')).toBeUndefined()
    expect(toText(null)).toBeUndefined()
    expect(toText(0)).toBe('0')
    expect(toText('\u00a0Айбек\u00a0')).toBe('Айбек')
  })
})

describe('toBirthDate', () => {
  it('ISO и ДД.ММ.ГГГГ — тот же день, без сдвига пояса', () => {
    expect(toBirthDate('2019-03-14')).toBe('2019-03-14')
    expect(toBirthDate('14.03.2019')).toBe('2019-03-14')
    expect(toBirthDate('3.4.2019')).toBe('2019-04-03')
    expect(toBirthDate('03/04/2019')).toBe('2019-04-03')
  })
  it('несуществующий день и мусор — INVALID_DATE, а не молча пусто', () => {
    expect(toBirthDate('30.02.2019')).toBe(INVALID_DATE)
    expect(toBirthDate('2019-02-30')).toBe(INVALID_DATE)
    expect(toBirthDate('вчера')).toBe(INVALID_DATE)
  })
  it('пустая ячейка — null', () => {
    expect(toBirthDate('')).toBeNull()
    expect(toBirthDate(undefined)).toBeNull()
  })
  it('серийная дата Excel — числом и строкой', () => {
    expect(excelSerialToIso(43538)).toBe('2019-03-14')
    expect(toBirthDate(43538)).toBe('2019-03-14')
    expect(toBirthDate('43538')).toBe('2019-03-14')
    expect(excelSerialToIso(1)).toBe('1900-01-01')
    expect(excelSerialToIso(61)).toBe('1900-03-01')
  })
})

describe('mapImportHeaders / tableToImportRows', () => {
  it('узнаёт заголовки без регистра, ё/е и звёздочек', () => {
    expect(mapImportHeaders(['ФИО ребенка*', 'Дата рождения', 'Родитель', 'Телефон'])).toEqual({
      full_name: 0,
      birth_date: 1,
      payer_name: 2,
      payer_phone: 3,
    })
  })
  it('строки с номерами файла, пустые пропущены, нехватка колонок видна', () => {
    const { rows, missing } = tableToImportRows([
      ['Ученик', 'Родитель', 'Телефон', 'ДР'],
      ['Айбек', 'Гульмира', '0700 123 456', '14.03.2019'],
      ['', '', '', ''],
      ['Нурлан', 'Гульмира', '0700123456', ''],
    ])
    expect(missing).toEqual([])
    expect(rows.map((r) => [r.row_no, r.full_name, r.birth_date])).toEqual([
      [2, 'Айбек', '2019-03-14'],
      [4, 'Нурлан', null],
    ])
    expect(tableToImportRows([['Ученик']]).missing).toEqual(['payer_name', 'payer_phone'])
  })
  it('пачки по 50', () => {
    expect(chunkRows(Array.from({ length: 120 }, (_, i) => i)).map((c) => c.length)).toEqual([50, 50, 20])
  })
})
