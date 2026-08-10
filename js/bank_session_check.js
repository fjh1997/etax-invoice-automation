// 检查顶页登录状态
(() => {
  const txt = document.body.innerText.replace(/\s+/g, ' ');
  const hasLogin = !!document.querySelector('#loginForm, .login-box, iframe[src*="Login"]');
  const user = (txt.match(/杭州[^ ]{0,20}|欢迎您[^\s]{0,20}|用户[^\s]{0,12}/) || [''])[0];
  return {
    url: location.href,
    head: txt.slice(0, 300),
    hasLoginHint: hasLogin,
    user,
    menuAnchors: document.querySelectorAll('#menu a[onclick]').length
  };
})()
