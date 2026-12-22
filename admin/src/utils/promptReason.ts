import { ElMessageBox } from 'element-plus'

export async function promptReason(title: string, action: string, minLength = 1) {
  const message = `请输入${action}原因`
  try {
    const result = await ElMessageBox.prompt(message, title, {
      confirmButtonText: '确定',
      cancelButtonText: '取消',
      inputValidator: (value) =>
        (value ?? '').trim().length >= minLength ||
        (minLength > 1 ? `${action}原因至少需要${minLength}个字符` : message),
    })
    return typeof result === 'object' ? result.value.trim() : null
  } catch (error) {
    if (error === 'cancel' || error === 'close') return null
    throw error
  }
}
