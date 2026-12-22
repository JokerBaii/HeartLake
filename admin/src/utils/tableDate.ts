import dayjs from 'dayjs'

export function tableDate(value?: string) {
  if (!value) return '—'
  const date = dayjs(value)
  return date.isValid() ? date.format('YYYY-MM-DD HH:mm') : '—'
}

export function dateColumn(_row: unknown, _column: unknown, value: string) {
  return tableDate(value)
}
