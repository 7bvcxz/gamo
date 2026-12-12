'use client';

import { game, site } from '../lib/links.js';
import React from 'react';

const GAMES = [
  {
    name: 'Motorio',
    path: game('/motorio/'),
    blurb:
      '얼어붙은 고원에서 고양이 작업자와 공장을 세웁니다. 하루가 끝나면 그날 모은 열이 정산되고, 공장과 온기는 다음 날로 이어집니다.',
    extra: [
      { href: site('/motorio/graphic/'), label: '그래픽' },
      { href: site('/motorio/graphic/proposals/'), label: '그래픽 제안' },
      { href: site('/motorio/doc/'), label: '문서' },
    ],
  },
  {
    name: 'Momonium',
    path: game('/momonium/'),
    blurb:
      '바다 한가운데 2×2 섬에서 $10으로 시작합니다. 밭을 일구고 땅을 한 칸씩 넓히며, 모모들이 일을 이어받아 섬이 문명이 됩니다.',
    extra: [{ href: site('/momonium/doc/'), label: '문서' }],
  },
  {
    name: 'Windup',
    path: game('/windup/'),
    blurb:
      '잊힌 양복점 공방에서 놋쇠 태엽을 감습니다. 감은 힘이 잠든 태엽 인형을 깨우고, 깨어난 인형이 다음 인형을 함께 감아 공방이 살아납니다.',
    extra: [{ href: site('/windup/doc/'), label: '문서' }],
  },
  {
    name: 'Popcorn & Glory',
    path: game('/popcorn-glory/#factory'),
    blurb:
      '3층 팝콘 공장. 냄비를 누르고 있다가 금색에서 떼면 팝콘이 터지고, 팝콘은 유리관을 타고 포장 층을 지나 계산대의 손님에게 갑니다. 기계 40종, 맛 다섯, 뉴스와 대회. 출시 후보 0.48.1.',
    extra: [{ href: site('/popcorn-glory/doc/'), label: '문서' }],
  },
  {
    name: 'Snowball Relay',
    path: game('/snowball-relay/'),
    blurb:
      '가볍게 한 번 밀면 눈덩이가 혼자 굴러가며 눈을 모아 커집니다. 손은 가끔, 눈덩이는 계속. 증분 게임 POC.',
    extra: [{ href: site('/snowball-relay/doc/'), label: '문서' }],
  },
  {
    name: 'Bubble Wrap Empire',
    path: game('/bubble-wrap-empire/'),
    blurb:
      '가볍게 한 번 누르면 뽁뽁이 하나가 터지고, 놓은 뒤 터짐이 파도처럼 번집니다. 한 번에 터지는 수가 늘어나는 증분 게임 POC.',
    extra: [{ href: site('/bubble-wrap-empire/doc/'), label: '문서' }],
  },
  {
    name: 'quadrillion corn',
    path: game('/quadrillion-corn/'),
    blurb:
      '가을 옥수수밭에서 걸어 다니며 총 1조 개의 옥수수를 거두는 가로 화면 증분 게임. 지금은 기반 공사 중인 개발 빌드(게임플레이 없음). 이름은 임시입니다.',
    extra: [{ href: site('/quadrillion-corn/doc/'), label: '문서' }],
  },
  {
    name: 'Gunslinger',
    path: game('/gunslinger/'),
    blurb:
      '서부 총잡이 1대1 한방 대결. 2~6초 뒤 신호가 뜨고, 먼저 뽑은 쪽이 이깁니다. 먼저 움직이면 반칙패.',
    extra: [{ href: site('/gunslinger/doc/'), label: '문서' }],
  },
  {
    name: 'looproom',
    path: game('/looproom/'),
    blurb:
      '한 화면에 한 방. 미니맵 없이 18개의 방을 머릿속 지도로 찾아갑니다. 가짜 문을 지나면 시작 방으로 돌아갑니다.',
    extra: [{ href: site('/looproom/doc/'), label: '문서' }],
  },
  {
    name: 'Nowhere',
    path: game('/nowhere/'),
    blurb: '방과 방을 오가는 실험용 프로토타입.',
  },
];

function Home() {
  return (
    <>
      <header className="hero">
        <h1>gamo</h1>
        <p>
          Godot으로 만든 게임 모음. 설치 없이 브라우저에서 바로 실행됩니다.
        </p>
        <a className="btn primary" href={game('/motorio/')}>
          Motorio: Motorio 플레이
        </a>
        <a className="btn" href={site('/doc/')}>
          문서
        </a>
      </header>
      <section className="games">
        <div className="cards">
          {GAMES.map((game) => (
            <div className="card" key={game.path}>
              <a href={game.path}>
                <b>{game.name}</b>
                <span>{game.blurb}</span>
              </a>
              {game.extra && (
                <p className="card-links">
                  {game.extra.map((link) => (
                    <a key={link.href} href={link.href}>
                      {link.label}
                    </a>
                  ))}
                </p>
              )}
            </div>
          ))}
        </div>
      </section>
    </>
  );
}

export default Home;
