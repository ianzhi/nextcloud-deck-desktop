#!/usr/bin/env node
// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later
// 本地假 Nextcloud：实现这个客户端用到的接口，方便没有真服务器时跑通
// 「浏览器授权 → 拿应用密码 → 看板 / 列 / 卡片」整条链路。
//
//   node tools/mock-nextcloud.mjs [port]
//
// 设置页填 http://127.0.0.1:8899 点「用浏览器登录」，浏览器里点一下授权即可。

import { createServer } from 'node:http';

const port = Number(process.argv[2] || 8899);
const base = `http://127.0.0.1:${port}`;
const TOKEN = 'mock-token-123';
const APP_PASSWORD = 'mock-app-password-XYZ-9f2c';

// 两个假账号，用来验证多账号与切换（同一个服务器上两个用户）。
const USERS = {
  ianzhi: { displayName: 'Ian Zhi', password: APP_PASSWORD },
  bob: { displayName: 'Bob Chen', password: 'mock-app-password-bob-7a1e' },
};

let approved = false;
let approvedUser = 'ianzhi';
let cardSeq = 200;

const boards = [
  {
    id: 1,
    owner: 'ianzhi',
    title: '亚马逊运营',
    color: '0082C9',
    archived: false,
    labels: [
      { id: 1, title: '新品', color: 'FF7A00' },
      { id: 2, title: '广告', color: '31CC7C' },
      { id: 3, title: '合规', color: 'FF5F57' },
    ],
    stacks: [
      {
        id: 11,
        boardId: 1,
        title: '待办',
        order: 1,
        archived: false,
        cards: [
          {
            id: 101,
            stackId: 11,
            title: '改 A+ 首屏（对比竞品三张图）',
            description: '先看 1 星差评里的共性问题，再定首屏文案。',
            type: 'plain',
            order: 1,
            lastModified: 1700000000,
            archived: false,
            duedate: null,
            labels: [{ id: 1, title: '新品', color: 'FF7A00' }],
            commentsCount: 2,
            attachmentCount: 1,
          },
          {
            id: 102,
            stackId: 11,
            title: '韩国站 VAT 资料补齐',
            description: '',
            type: 'plain',
            order: 2,
            lastModified: 1700000001,
            archived: false,
            duedate: '2026-12-20T00:00:00+00:00',
            labels: [{ id: 3, title: '合规', color: 'FF5F57' }],
            commentsCount: 0,
            attachmentCount: 0,
          },
        ],
      },
      {
        id: 12,
        boardId: 1,
        title: '进行中',
        order: 2,
        archived: false,
        cards: [
          {
            id: 103,
            stackId: 12,
            title: 'Vine 计划催评话术',
            description: '按站点分三版：美 / 英 / 日。',
            type: 'plain',
            order: 1,
            lastModified: 1700000002,
            archived: false,
            duedate: null,
            labels: [{ id: 2, title: '广告', color: '31CC7C' }],
            commentsCount: 0,
            attachmentCount: 0,
          },
        ],
      },
      {
        id: 13,
        boardId: 1,
        title: '已完成',
        order: 3,
        archived: false,
        cards: [],
      },
    ],
  },
  {
    id: 2,
    owner: 'ianzhi',
    title: '选品池',
    color: '31CC7C',
    archived: false,
    labels: [{ id: 9, title: '待验证', color: 'FFB020' }],
    stacks: [
      {
        id: 21,
        boardId: 2,
        title: '候选',
        order: 1,
        archived: false,
        cards: [
          {
            id: 201,
            stackId: 21,
            title: '棒球卡收纳盒（9 格）',
            description: '看卖家精灵的月搜索量与专利风险。',
            type: 'plain',
            order: 1,
            lastModified: 1700000010,
            archived: false,
            duedate: null,
            labels: [{ id: 9, title: '待验证', color: 'FFB020' }],
            commentsCount: 0,
            attachmentCount: 0,
          },
        ],
      },
    ],
  },
  {
    id: 3,
    owner: 'bob',
    title: '个人待办',
    color: 'FF7A00',
    archived: false,
    labels: [{ id: 21, title: '生活', color: '0082C9' }],
    stacks: [
      {
        id: 31,
        boardId: 3,
        title: '今天要做',
        order: 1,
        archived: false,
        cards: [
          {
            id: 301,
            stackId: 31,
            title: '去银行更新卡信息',
            description: '带身份证与旧卡。',
            type: 'plain',
            order: 1,
            lastModified: 1700000100,
            archived: false,
            duedate: null,
            labels: [{ id: 21, title: '生活', color: '0082C9' }],
            commentsCount: 0,
            attachmentCount: 0,
          },
        ],
      },
    ],
  },
];

const json = (res, code, body) => {
  res.writeHead(code, { 'content-type': 'application/json; charset=utf-8' });
  res.end(JSON.stringify(body));
};

const readBody = (req) =>
  new Promise((resolve) => {
    let raw = '';
    req.on('data', (c) => (raw += c));
    req.on('end', () => {
      try {
        resolve(raw ? JSON.parse(raw) : {});
      } catch {
        resolve({});
      }
    });
  });

const userOf = (req) => {
  const header = req.headers.authorization || '';
  if (!header.startsWith('Basic ')) return 'ianzhi';
  const decoded = Buffer.from(header.slice(6), 'base64').toString('utf8');
  const [user] = decoded.split(':');
  return USERS[user] ? user : 'ianzhi';
};
const boardsOf = (user) => boards.filter((b) => (b.owner || 'ianzhi') === user);
const findBoard = (id) => boards.find((b) => b.id === Number(id));
const findStack = (board, id) => board?.stacks.find((s) => s.id === Number(id));
const allCards = (board) => board.stacks.flatMap((s) => s.cards);

function stripBoard(board, withStacks = true) {
  return {
    id: board.id,
    title: board.title,
    color: board.color,
    archived: board.archived,
    labels: board.labels,
    ...(withStacks ? { stacks: board.stacks } : {}),
  };
}

const server = createServer(async (req, res) => {
  const url = new URL(req.url, base);
  const path = url.pathname;
  const method = req.method;

  // --- Login Flow v2 ---
  if (method === 'POST' && path === '/index.php/login/v2') {
    approved = false;
    approvedUser = 'ianzhi';
    return json(res, 200, {
      poll: { token: TOKEN, endpoint: `${base}/index.php/login/v2/poll` },
      login: `${base}/login/flow`,
    });
  }
  if (method === 'GET' && path === '/login/flow') {
    res.writeHead(200, { 'content-type': 'text/html; charset=utf-8' });
    return res.end(`<!doctype html><meta charset="utf-8">
      <title>Mock Nextcloud 授权</title>
      <body style="font:16px -apple-system;padding:60px;background:#17171b;color:#eee">
      <h2>Mock Nextcloud</h2>
      <p>这是本地假服务器。点下面的按钮 = 在真 Nextcloud 里点「授权」。</p>
      <p><a href="/login/approve?user=ianzhi" style="display:inline-block;background:#4c8dff;color:#fff;padding:12px 28px;border-radius:8px;text-decoration:none">以 ianzhi 授权</a></p>
      <p><a href="/login/approve?user=bob" style="display:inline-block;background:#31cc7c;color:#08280f;padding:12px 28px;border-radius:8px;text-decoration:none">以 bob 授权</a></p>
      </body>`);
  }
  if (method === 'GET' && path === '/login/approve') {
    approved = true;
    approvedUser = USERS[url.searchParams.get('user') || 'ianzhi']
      ? url.searchParams.get('user') || 'ianzhi'
      : 'ianzhi';
    res.writeHead(200, { 'content-type': 'text/html; charset=utf-8' });
    return res.end('<meta charset="utf-8"><body style="font:16px -apple-system;padding:60px">已授权，可以关掉这个页面回 Deck 了。</body>');
  }
  if (method === 'POST' && path === '/index.php/login/v2/poll') {
    if (!approved) return json(res, 404, {});
    return json(res, 200, {
      server: base,
      loginName: approvedUser,
      appPassword: USERS[approvedUser].password,
    });
  }

  // --- OCS：账号显示名 ---
  if (method === 'GET' && path === '/ocs/v2.php/cloud/user') {
    const user = userOf(req);
    return json(res, 200, {
      ocs: {
        meta: { status: 'ok', statuscode: 200 },
        data: { id: user, displayname: USERS[user].displayName },
      },
    });
  }

  // --- Deck API v1.1：附件列表（空列表就够界面走通空状态） ---
  const api11 = path.match(
    /^\/index\.php\/apps\/deck\/api\/v1\.1\/boards\/\d+\/stacks\/\d+\/cards\/\d+\/attachments$/,
  );
  if (api11 && method === 'GET') return json(res, 200, []);

  // --- Deck API ---
  const api = path.match(/^\/index\.php\/apps\/deck\/api\/v1\.0(\/.*)$/);
  if (!api) {
    console.log('404', method, path);
    return json(res, 404, { error: 'not implemented in mock', path });
  }
  const rest = api[1];

  if (rest === '/boards' && method === 'GET') {
    return json(
      res,
      200,
      boardsOf(userOf(req)).map((b) => stripBoard(b, false)),
    );
  }
  if (rest === '/boards' && method === 'POST') {
    const body = await readBody(req);
    const board = {
      owner: userOf(req),
      id: 90 + boards.length,
      title: body.title || '新看板',
      color: body.color || '0082C9',
      archived: false,
      labels: [],
      stacks: [],
    };
    boards.push(board);
    return json(res, 200, stripBoard(board, false));
  }

  let m = rest.match(/^\/boards\/(\d+)$/);
  if (m) {
    const board = findBoard(m[1]);
    if (!board) return json(res, 404, {});
    // 真实 Deck 的 GET /boards/{id} 只给元数据，不含 stacks；
    // 列与卡片在 GET /boards/{id}/stacks，这里保持一致。
    if (method === 'GET') return json(res, 200, stripBoard(board, false));
    if (method === 'PUT') {
      const body = await readBody(req);
      Object.assign(board, {
        title: body.title ?? board.title,
        color: body.color ?? board.color,
        archived: body.archived ?? board.archived,
      });
      return json(res, 200, stripBoard(board, false));
    }
    if (method === 'DELETE') {
      boards.splice(boards.indexOf(board), 1);
      return json(res, 200, {});
    }
  }

  m = rest.match(/^\/boards\/(\d+)\/stacks$/);
  if (m && method === 'GET') {
    const board = findBoard(m[1]);
    if (!board) return json(res, 404, {});
    // 和真实 API 一样：只返回未归档的列，每列带 cards。
    return json(
      res,
      200,
      board.stacks.filter((stack) => !stack.archived),
    );
  }
  if (m && method === 'POST') {
    const board = findBoard(m[1]);
    const body = await readBody(req);
    const stack = {
      id: 50 + allCards(board).length + board.stacks.length,
      boardId: board.id,
      title: body.title || '新列',
      order: body.order ?? board.stacks.length + 1,
      archived: false,
      cards: [],
    };
    board.stacks.push(stack);
    return json(res, 200, stack);
  }

  m = rest.match(/^\/boards\/(\d+)\/stacks\/(\d+)$/);
  if (m) {
    const board = findBoard(m[1]);
    const stack = findStack(board, m[2]);
    if (!stack) return json(res, 404, {});
    if (method === 'PUT') {
      const body = await readBody(req);
      Object.assign(stack, {
        title: body.title ?? stack.title,
        order: body.order ?? stack.order,
        archived: body.archived ?? stack.archived,
      });
      return json(res, 200, stack);
    }
    if (method === 'DELETE') {
      board.stacks.splice(board.stacks.indexOf(stack), 1);
      return json(res, 200, {});
    }
  }

  m = rest.match(/^\/boards\/(\d+)\/stacks\/(\d+)\/archive$/);
  if (m && method === 'POST') {
    const stack = findStack(findBoard(m[1]), m[2]);
    stack?.cards.forEach((c) => (c.archived = true));
    return json(res, 200, {});
  }

  m = rest.match(/^\/boards\/(\d+)\/stacks\/(\d+)\/cards$/);
  if (m && method === 'POST') {
    const stack = findStack(findBoard(m[1]), m[2]);
    if (!stack) return json(res, 404, {});
    const body = await readBody(req);
    // 真实 Deck 要求 title / type / order 必填，缺了返回 400。
    if (!body.title || !body.type || body.order == null) {
      return json(res, 400, {
        message: 'title, type and order are required',
      });
    }
    const card = {
      id: ++cardSeq,
      stackId: stack.id,
      title: body.title || '（无标题）',
      description: body.description || '',
      type: 'plain',
      order: body.order ?? stack.cards.length + 1,
      lastModified: Math.floor(Date.now() / 1000),
      archived: false,
      duedate: body.duedate ?? null,
      labels: [],
      commentsCount: 0,
      attachmentCount: 0,
    };
    stack.cards.push(card);
    return json(res, 200, card);
  }

  m = rest.match(/^\/boards\/(\d+)\/stacks\/(\d+)\/cards\/(\d+)$/);
  if (m) {
    const stack = findStack(findBoard(m[1]), m[2]);
    const card = stack?.cards.find((c) => c.id === Number(m[3]));
    if (!card) return json(res, 404, {});
    if (method === 'PUT') {
      const body = await readBody(req);
      Object.assign(card, {
        title: body.title ?? card.title,
        description: body.description ?? card.description,
        archived: body.archived ?? card.archived,
        duedate: 'duedate' in body ? body.duedate : card.duedate,
        order: body.order ?? card.order,
        lastModified: Math.floor(Date.now() / 1000),
      });
      if (Array.isArray(body.labels)) {
        const board = findBoard(m[1]);
        card.labels = board.labels.filter((l) => body.labels.includes(l.id));
      }
      return json(res, 200, card);
    }
    if (method === 'DELETE') {
      stack.cards.splice(stack.cards.indexOf(card), 1);
      return json(res, 200, {});
    }
  }

  m = rest.match(/^\/boards\/(\d+)\/stacks\/(\d+)\/cards\/(\d+)\/reorder$/);
  if (m && method === 'PUT') {
    const board = findBoard(m[1]);
    const from = findStack(board, m[2]);
    const card = from?.cards.find((c) => c.id === Number(m[3]));
    if (!card) return json(res, 404, {});
    const body = await readBody(req);
    from.cards.splice(from.cards.indexOf(card), 1);
    const to = findStack(board, body.stackId ?? m[2]) ?? from;
    card.stackId = to.id;
    card.order = body.order ?? to.cards.length + 1;
    to.cards.push(card);
    return json(res, 200, card);
  }

  console.log('404', method, path);
  json(res, 404, { error: 'not implemented in mock', path });
});

server.listen(port, '127.0.0.1', () => {
  console.log(`mock nextcloud on ${base}`);
  console.log(`登录名 ianzhi / 应用密码 ${APP_PASSWORD}`);
});
