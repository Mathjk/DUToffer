import { common } from '@kit.AbilityKit';

// Configure a policy for your own distribution before publishing an app.
export const HOSTED_PRIVACY_URL: string = '';

/** 打开发行方配置的隐私政策。 */
export async function openHostedPrivacy(context: common.UIAbilityContext): Promise<boolean> {
  if (!HOSTED_PRIVACY_URL.startsWith('https://')) {
    return false;
  }
  try {
    await context.openLink(HOSTED_PRIVACY_URL, { appLinkingOnly: false });
    return true;
  } catch (e) {
    // 调用方展示失败提示，始终留在当前页面。
    return false;
  }
}
