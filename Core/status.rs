// One operation only. No proxy, redirects, DNS, file access, or persistent connections.
use std::io::{Read, Write};
use std::net::{Ipv4Addr, SocketAddr, TcpStream};
use std::time::{Duration, Instant};

fn payload(response: &[u8]) -> Option<&[u8]> {
    let split = response.windows(4).position(|x| x == b"\r\n\r\n")?;
    let mut lines = std::str::from_utf8(&response[..split]).ok()?.split("\r\n");
    let mut status = lines.next()?.split_ascii_whitespace();
    if !matches!(status.next(), Some("HTTP/1.0" | "HTTP/1.1")) || status.next()? != "200" {
        return None;
    }
    let mut length = None;
    for line in lines {
        let (key, value) = line.split_once(':')?;
        if key.eq_ignore_ascii_case("transfer-encoding") {
            return None;
        }
        if key.eq_ignore_ascii_case("content-length") {
            if length.is_some() {
                return None;
            }
            length = Some(value.trim().parse::<usize>().ok()?);
        }
    }
    let body = &response[split + 4..];
    (length? == body.len()).then_some(body)
}

fn exchange(port: u16, version: u32, token: &[u8], body: &mut [u8]) -> Option<usize> {
    if port == 0
        || !(1..=100).contains(&version)
        || token.is_empty()
        || !token.iter().all(u8::is_ascii_graphic)
    {
        return None;
    }
    let token = std::str::from_utf8(token).ok()?;
    let json = format!(r#"{{"command":"status","version":{version}}}"#);
    let request = format!("POST /control HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\nAuthorization: Bearer {token}\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{json}", json.len());
    let timeout = Duration::from_millis(65);
    let deadline = Instant::now() + timeout;
    let address = SocketAddr::from((Ipv4Addr::LOCALHOST, port));
    let mut socket = TcpStream::connect_timeout(&address, timeout).ok()?;
    socket
        .set_write_timeout(Some(deadline.checked_duration_since(Instant::now())?))
        .ok()?;
    socket.write_all(request.as_bytes()).ok()?;
    let mut data = [0u8; 16384];
    let mut pos = 0;
    loop {
        socket
            .set_read_timeout(Some(deadline.checked_duration_since(Instant::now())?))
            .ok()?;
        let n = socket.read(&mut data[pos..]).ok()?;
        if n == 0 {
            break;
        }
        pos += n;
        if pos == data.len() {
            return None;
        }
    }
    let result = payload(&data[..pos])?;
    body.get_mut(..result.len())?.copy_from_slice(result);
    Some(result.len())
}

/// # Safety
/// token and body must be distinct, valid buffers for the duration of the call.
/// The caller owns both. Zero means the capture state is unknown.
#[no_mangle]
pub unsafe extern "C" fn offcomms_status(
    port: u16,
    version: u32,
    token: *const u8,
    length: usize,
    body: *mut u8,
    capacity: usize,
) -> usize {
    if token.is_null() || body.is_null() || length > 2048 || capacity > 16384 {
        return 0;
    }
    let token = unsafe { std::slice::from_raw_parts(token, length) };
    let body = unsafe { std::slice::from_raw_parts_mut(body, capacity) };
    exchange(port, version, token, body).unwrap_or(0)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn incomplete_redirect_duplicate_and_chunked_responses_are_unknown() {
        assert_eq!(
            payload(b"HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\n{}"),
            Some(&b"{}"[..])
        );
        for response in [
            "HTTP/1.1 302 Redirect\r\nContent-Length: 2\r\n\r\n{}",
            "HTTP/1.1 200 OK\r\nContent-Length: 3\r\n\r\n{}",
            "HTTP/1.1 200 OK\r\nContent-Length: 2\r\nContent-Length: 2\r\n\r\n{}",
            "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\nContent-Length: 2\r\n\r\n{}",
            "HTTP/1.1 200 OK\r\n\r\n{}",
        ] {
            assert!(payload(response.as_bytes()).is_none());
        }
        assert!(exchange(1234, 6, b"bad\r\n", &mut [0; 32]).is_none());
    }
}
