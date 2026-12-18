const encoder = new TextEncoder();
function toBase64(buffer) {
  return btoa(String.fromCharCode(...new Uint8Array(buffer)));
}
function fromBase64(value) {
  return Uint8Array.from(atob(value), c => c.charCodeAt(0));
}
export async function hashPassword(password) {
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const key = await crypto.subtle.importKey("raw", encoder.encode(password), "PBKDF2", false, ["deriveBits"]);
  const bits = await crypto.subtle.deriveBits({name:"PBKDF2",salt,iterations:210000,hash:"SHA-256"},key,256);
  return {password_hash:toBase64(bits),password_salt:toBase64(salt),password_iterations:210000};
}
export async function verifyPassword(password,user) {
  try {
    const key = await crypto.subtle.importKey("raw",encoder.encode(password),"PBKDF2",false,["deriveBits"]);
    const bits = await crypto.subtle.deriveBits({name:"PBKDF2",salt:fromBase64(user.password_salt),iterations:Number(user.password_iterations||210000),hash:"SHA-256"},key,256);
    const actual=new Uint8Array(bits),expected=fromBase64(user.password_hash);
    if(actual.length!==expected.length)return false;
    let diff=0;for(let i=0;i<actual.length;i++)diff|=actual[i]^expected[i];
    return diff===0;
  } catch { return false; }
}
